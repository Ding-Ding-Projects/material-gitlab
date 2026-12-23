# frozen_string_literal: true

module ArtifactRegistry
  # Reconciles the two billing conditions the registry holds for each provisioned namespace, the
  # suspension and the usage-limit block, against the plan behind it and the CustomersDot verdict.
  # The suspension half also sends the lapse and suspension notices and records them on the mapping row.
  #
  # A run reconciles both conditions, a lift sweep only lifts limit blocks, and the renewal trigger
  # reconciles only the suspension. Every condition call is idempotent, so a failed or repeated call
  # is retried by the next run rather than handled here.
  class BillingStateDriverService
    include Gitlab::Utils::StrongMemoize

    MODES = %i[run sweep renewal].freeze

    GRACE_PERIOD = 14.days

    ACTIVE_STATUS = 'active'
    LIMIT_BLOCKED_STATUS = 'limit_blocked'
    SUSPENDED_STATUS = 'suspended'
    # A status that outranks a condition hides whether the registry holds it, so the driver applies
    # or lifts the condition anyway.
    STATUSES_MASKING_SUSPENSION = %w[disabled blocked deleted purged].freeze
    STATUSES_MASKING_LIMIT_BLOCK = [SUSPENDED_STATUS, *STATUSES_MASKING_SUSPENSION].freeze
    KNOWN_STATUSES = [ACTIVE_STATUS, LIMIT_BLOCKED_STATUS, *STATUSES_MASKING_LIMIT_BLOCK].freeze

    NOTICE_COLUMNS = %i[lapse_notice_sent_at suspension_date suspension_notice_sent_at].freeze

    REGISTRY_LICENSE_PLANS = [::License::PREMIUM_PLAN, ::License::ULTIMATE_PLAN].freeze
    # The GitLab.com plans that map to a registry license, without the free trials.
    REGISTRY_PLANS = (
      ::GitlabSubscriptions::Features::LICENSE_PLANS_TO_SAAS_PLANS.values_at(*REGISTRY_LICENSE_PLANS).flatten -
      ::GitlabSubscriptions::SystemDefined::Plan::FREE_TRIAL_PLANS
    ).freeze

    COUNTERS = (
      %i[unrecognized_status unreadable_plan unusable_billing_anchor unresolved_namespace failed_call] +
      PlanLapseNotices::COUNTERS
    ).freeze

    # The reasons the resolve-unknown counter labels as themselves. Any other reason from
    # CustomersDot becomes `other`, so a new reason adds no time series per value.
    METRIC_BLOCK_REASONS = (
      UsageLimitResolver::BLOCKING_REASONS + UsageLimitResolver::NAMESPACE_VERDICT_REASONS +
      UsageLimitResolver::LICENSE_VERDICT_REASONS + %w[resolution_error]
    ).freeze
    private_constant :METRIC_BLOCK_REASONS

    # payer is the anchor's group on GitLab.com, and nil elsewhere, where the instance license is the plan.
    Entry = Struct.new(:mapping, :namespace, :payer, :anchor_usable, keyword_init: true)

    # @param mode [Symbol] one of MODES
    # @param mappings [ActiveRecord::Relation<ArtifactRegistry::NamespaceMapping>]
    def initialize(mode:, mappings: NamespaceMapping.all)
      raise ArgumentError, "unknown mode: #{mode.inspect}" unless MODES.include?(mode)

      @mode = mode
      @mappings = mappings
      @counts = COUNTERS.index_with(0)
      @alerting_faults = 0
    end

    # @return [ServiceResponse]
    def execute
      case mode
      when :run then run
      when :sweep then sweep
      when :renewal then renewal
      end

      ServiceResponse.success(payload: { counts: counts.merge(plan_lapse_notices.counts) })
    end

    private

    attr_reader :mode, :mappings, :counts

    # @note Every suspension call goes out before the first resolve call, so a slow CustomersDot
    #   never delays a suspension.
    def run
      entries = []

      each_mapping do |mapping|
        entry = read_entry(mapping)
        next unless entry

        reconcile_suspension(entry) if driver_enabled?(mapping)
        entries << entry
      end

      entries.each { |entry| reconcile_limit_block(entry) }

      run_counter.increment(faulted: (@alerting_faults > 0).to_s)
    end

    # @note Only mappings with a recorded block are read, so a block set before the record existed waits for the run.
    def sweep
      return unless gitlab_com? || connected_instance?

      each_mapping(mappings.with_recorded_limit_block) do |mapping|
        # The run lifts a flag-off block on its own, so the sweep skips it.
        next unless limit_block_enabled?(mapping)

        namespace = read_namespace(mapping)
        next unless namespace && namespace.status == LIMIT_BLOCKED_STATUS

        reconcile_limit_block(build_entry(mapping, namespace))
      end
    end

    # @note With the driver flag off for an organization, its suspensions hold, even after a
    #   renewal, until the flag is back on and the next run reconciles them.
    def renewal
      each_mapping do |mapping|
        next unless driver_enabled?(mapping)

        entry = read_entry(mapping)
        reconcile_suspension(entry) if entry
      end
    end

    # @param relation [ActiveRecord::Relation<ArtifactRegistry::NamespaceMapping>]
    def each_mapping(relation = mappings, &block)
      relation.find_each(&block) # rubocop:disable CodeReuse/ActiveRecord -- false positive, the block-pass is parsed as an argument
    end

    def read_entry(mapping)
      namespace = read_namespace(mapping)
      build_entry(mapping, namespace) if namespace
    end

    # @note A live read: the render path's cache is for display, and acting on it would act on a
    #   stale status.
    def read_namespace(mapping)
      namespace = client.namespace(uuid: mapping.ar_namespace_id)
      return namespace if namespace

      # A 404 during a rolling deploy does not prove the namespace is gone, so the row stays.
      counts[:unresolved_namespace] += 1
      logger.warn(log_data(mapping, message: 'billing state driver: namespace does not resolve'))
      nil
    rescue Client::Error => e
      record_failure(mapping, :namespace, e)
      nil
    end

    def build_entry(mapping, namespace)
      counts[:unrecognized_status] += 1 unless KNOWN_STATUSES.include?(namespace.status)

      usable, payer = resolve_anchor(namespace)
      counts[:unusable_billing_anchor] += 1 unless usable

      Entry.new(mapping: mapping, namespace: namespace, payer: payer, anchor_usable: usable)
    end

    # @note The registry's row is the authority on the payer, so the driver never re-derives it here.
    def resolve_anchor(namespace)
      return [false, nil] unless BillingAnchor.group_anchor?(namespace)

      # Outside GitLab.com every namespace is on the instance license, so the group need not exist.
      return [true, nil] unless gitlab_com?

      group = BillingAnchor.top_level_group(namespace)
      group ? [true, group] : [false, nil]
    end

    def reconcile_suspension(entry)
      return unless entry.anchor_usable

      # Off GitLab.com the first uncovered day is the lapse date: the license expiry date once
      # License#expired? holds, which reads the host's local date. A lower license lapses the registry
      # on the day it starts.
      first_uncovered_day = entry.payer ? group_first_uncovered_day(entry.payer) : instance_lapse_date

      if first_uncovered_day == :unreadable
        counts[:unreadable_plan] += 1
        return
      end

      # The renewal trigger acts only on a renewed plan; a lapsed plan waits for the next run, which sends the
      # notices before it suspends.
      return if first_uncovered_day && mode == :renewal

      reconcile_notice_record(entry, first_uncovered_day)

      status = entry.namespace.status

      # The unsuspend arm names the statuses it acts on, so an unrecognized one never lifts a suspension.
      if due_for_suspension?(entry, first_uncovered_day)
        suspended = status == SUSPENDED_STATUS || condition_call(entry, :suspend)
        send_suspension_notice(entry) if suspended && entry.mapping.suspension_notice_sent_at.nil?
      elsif status == SUSPENDED_STATUS || STATUSES_MASKING_SUSPENSION.include?(status)
        condition_call(entry, :unsuspend)
      end
    end

    # @note The lapse notice waits until the first run on the UTC day after the first uncovered day, so
    #   a renewal that reaches GitLab by then sends no email and writes no column. On a host off UTC
    #   this wait runs from about 12 to 38 hours after the local expiry.
    def reconcile_notice_record(entry, first_uncovered_day)
      mapping = entry.mapping

      if first_uncovered_day.nil?
        clear_notice_record(mapping)
      else
        clear_notice_record(mapping) if notice_from_earlier_lapse?(mapping, first_uncovered_day)
        send_lapse_notice(entry) if mapping.lapse_notice_sent_at.nil? && today > first_uncovered_day
      end
    end

    # @note A later lapse starts over and sends its own notices.
    def clear_notice_record(mapping)
      return if NOTICE_COLUMNS.all? { |column| mapping[column].nil? }

      mapping.update_columns(NOTICE_COLUMNS.index_with(nil))
      nil
    end

    # @note A notice sent on or after the first uncovered day belongs to the current lapse, including one
    #   the earlier driver sent on that day. An earlier notice belongs to an earlier lapse whose renewal
    #   no run saw. That holds only while the first uncovered day of one lapse never moves later, and
    #   deleting a license can move it later.
    # @todo Track the license-deletion case: https://gitlab.com/gitlab-org/ops/artifact-registry/-/issues/2742
    def notice_from_earlier_lapse?(mapping, first_uncovered_day)
      suspension_date = mapping.suspension_date
      mapping.lapse_notice_sent_at.present? && suspension_date.present? &&
        mapping.lapse_notice_sent_at.utc.to_date < first_uncovered_day &&
        suspension_date <= first_uncovered_day + GRACE_PERIOD
    end

    # @note The hold in reconcile_notice_record sends the lapse notice only after the first uncovered day, so today
    #   is the later of the lapse date and the notice day, and for an expired license today + GRACE_PERIOD is never
    #   before License#grace_period_expired? turns true.
    def send_lapse_notice(entry)
      suspension_date = today + GRACE_PERIOD
      return unless plan_lapse_notices.send_lapse(mapping: entry.mapping, status: entry.namespace.status,
        payer: entry.payer, suspension_date: suspension_date)

      entry.mapping.update_columns(lapse_notice_sent_at: Time.current, suspension_date: suspension_date)
      nil
    end

    def send_suspension_notice(entry)
      return unless plan_lapse_notices.send_suspension(mapping: entry.mapping, status: entry.namespace.status,
        payer: entry.payer)

      entry.mapping.update_column(:suspension_notice_sent_at, Time.current)
      nil
    end

    def plan_lapse_notices
      PlanLapseNotices.new
    end
    strong_memoize_attr :plan_lapse_notices

    def due_for_suspension?(entry, first_uncovered_day)
      return false if first_uncovered_day.nil?

      mapping = entry.mapping
      return false unless mapping.lapse_notice_sent_at && mapping.suspension_date
      return false if mapping.suspension_date > today

      entry.payer.present? || instance_grace_period_over?
    end

    # @note A term still covers its end date, while a plan change stops covering on the day it happens.
    def group_first_uncovered_day(group)
      subscription = group.actual_gitlab_subscription
      return :unreadable unless subscription

      if REGISTRY_PLANS.include?(subscription.plan_name)
        end_date = subscription.end_date
        return end_date.next_day if end_date && end_date < today

        return
      end

      # The history row keeps the previous state of each change, so the last one on a registry plan
      # holds that term's end date and, as its creation time, the day the plan changed.
      last_registry_term = subscription.namespace.gitlab_subscription_histories
        .latest_with_hosted_plan_name_uids(registry_plan_uids)
      return :unreadable unless last_registry_term

      end_date = last_registry_term.end_date
      changed_on = last_registry_term.created_at.utc.to_date

      [end_date&.next_day, changed_on].compact.min
    end

    # @note One instance has one license, so the answer holds for every namespace of a run.
    # @return [Date, nil, :unreadable]
    def instance_lapse_date
      license = ::License.current

      if license.nil?
        # A missing license can come from a bad sync, so it starts no grace period.
        :unreadable
      elsif REGISTRY_LICENSE_PLANS.include?(license.plan) && !free_trial_license?(license)
        license.expires_at if license.expired?
      else
        replaced_license_lapse_date(license)
      end
    end
    strong_memoize_attr :instance_lapse_date

    # @note The license whose expiry starts the lapse. A license that replaced it holds a later
    #   expiry, so the grace check reads this license and not the current one.
    # @return [License, nil] nil when the lapse starts on the day the replacing license starts
    def instance_lapse_license
      license = ::License.current

      if license.nil?
        # A missing license starts no grace period, so no license reads the lapse.
        nil
      elsif REGISTRY_LICENSE_PLANS.include?(license.plan) && !free_trial_license?(license)
        license
      else
        replaced_lapse_license(license)
      end
    end
    strong_memoize_attr :instance_lapse_license

    # @note A lower license that replaces one including the registry starts the lapse on the day
    #   it starts. A later lower license, or a free trial, keeps the lapse date of that first one.
    #   A free trial starts no lapse of its own: with no lower license before it, the expiry of the
    #   replaced license is the lapse date, also when the trial started before that expiry.
    def replaced_license_lapse_date(license)
      previous = replaced_license(license)
      return :unreadable unless previous

      lower_starts_at = first_lower_license_starts_at(license, previous)
      replaced_nothing = license.expired? && ended_under_replaced_license?(license, today, previous)
      lower_starts_at ||= license.starts_at unless license.trial? || replaced_nothing

      [previous.expires_at, lower_starts_at].compact.min
    end

    # @note Of the lower licenses after the replaced one, the first that replaced it starts the lapse.
    #   A later lower license keeps that date. "After" is the License.history order, so a same-day
    #   reissue counts. The walk goes back from the current license, newest first.
    # @note An expired current license compares with today, so a license that ended under the replaced
    #   license is skipped as well.
    def first_lower_license_starts_at(license, previous)
      lower = ::License.history.select do |candidate|
        !candidate.trial? && REGISTRY_LICENSE_PLANS.exclude?(candidate.plan) &&
          candidate.starts_at <= license.starts_at &&
          (candidate.starts_at > previous.starts_at ||
            (candidate.starts_at == previous.starts_at && candidate.created_at > previous.created_at))
      end

      first_starts_at = nil
      base_starts_at = license.expired? ? today : license.starts_at

      lower.each do |candidate|
        next if ended_under_replaced_license?(candidate, first_starts_at || base_starts_at, previous)

        first_starts_at = candidate.starts_at
      end

      first_starts_at
    end

    # @note A lower license that ended before the next counted license started, while the replaced license
    #   was still valid, left the replaced license current again, so it replaced nothing.
    def ended_under_replaced_license?(candidate, next_starts_at, previous)
      ends_at = candidate.expires_at
      return false unless ends_at

      ends_at < next_starts_at && (previous.expires_at.nil? || ends_at < previous.expires_at)
    end

    # @note The license the current one replaced, the last one that included the registry.
    # @return [License, nil]
    def replaced_license(license)
      ::License.history.find do |candidate|
        candidate.id != license.id && !candidate.trial? && REGISTRY_LICENSE_PLANS.include?(candidate.plan) &&
          candidate.starts_at <= license.starts_at
      end
    end

    # @note The replaced license whose expiry starts the lapse. It is nil when the lapse starts on
    #   the day the replacing license starts.
    # @return [License, nil]
    def replaced_lapse_license(license)
      previous = replaced_license(license)

      previous if previous && instance_lapse_date == previous.expires_at
    end

    # @note A trial license with no paid license under it does not include the registry, the same
    #   test the activation check uses.
    def free_trial_license?(license)
      return false unless license.trial?

      billable_license = ::License.billable_license
      billable_license.nil? || billable_license.trial?
    end

    # @note An expired license suspends only after License::GRACE_PERIOD (License#grace_period_expired?).
    #   The check reads the license whose expiry started the lapse, not the current one. GitLab's
    #   own block, License.block_changes?, reads block_changes_at and can come later or never.
    def instance_grace_period_over?
      license = instance_lapse_license
      return true if license.nil?

      !license.expired? || license.grace_period_expired?
    end

    def reconcile_limit_block(entry)
      status = entry.namespace.status

      # Only this driver sets the block, so turning the flag off lifts every block it set. An instance
      # that is no longer connected lifts the blocks it got while it was.
      if !limit_block_enabled?(entry.mapping) || disconnected_instance?
        lift_limit_block(entry) if status == LIMIT_BLOCKED_STATUS
        return
      end

      verdict = gitlab_com? ? payer_verdict(entry) : instance_verdict_for(entry)
      return unless verdict

      if verdict.blocked?
        apply_limit_block(entry) unless status == LIMIT_BLOCKED_STATUS
      elsif verdict.allowed?
        # An active namespace holds no block, so a record left by a failed call lifts as a no-op that clears it.
        if status == LIMIT_BLOCKED_STATUS || STATUSES_MASKING_LIMIT_BLOCK.include?(status) ||
            (status == ACTIVE_STATUS && entry.mapping.limit_block_recorded_at)
          lift_limit_block(entry)
        end
      end
    end

    # @note The record is written before the call, and only when empty, so it keeps the first block
    #   since the last lift even when the call fails.
    # @param entry [Entry]
    def apply_limit_block(entry)
      mapping = entry.mapping
      return unless mapping.limit_block_recorded_at || write_recorded_block(mapping, Time.current)

      condition_call(entry, :limit_block)
    end

    # @param entry [Entry]
    def lift_limit_block(entry)
      mapping = entry.mapping
      return unless condition_call(entry, :unlimit_block)

      write_recorded_block(mapping, nil) if mapping.limit_block_recorded_at
    end

    # @param mapping [ArtifactRegistry::NamespaceMapping]
    # @param value [ActiveSupport::TimeWithZone, nil] the time of the block, nil to clear the record
    # @return [Boolean] whether the write succeeded
    def write_recorded_block(mapping, value)
      mapping.update_column(:limit_block_recorded_at, value)
      true
    rescue ActiveRecord::ActiveRecordError => e
      counts[:failed_call] += 1
      ::Gitlab::ErrorTracking.track_exception(e, log_data(mapping, action: :write_limit_block_record))
      false
    end

    def payer_verdict(entry)
      return unless entry.anchor_usable

      verdict = resolver.resolve(root_namespace_id: entry.namespace.billing_entity_id)
      record_unknown_verdict(verdict) if verdict.unknown?
      verdict
    end

    # @note The instance resolves whatever anchor a namespace holds, and the verdict applies only to a
    #   namespace with a usable anchor. A missing license can come from a bad sync, so it resolves nothing.
    # @return [UsageLimitResolver::Verdict, nil]
    def instance_verdict_for(entry)
      return unless instance_license

      verdict = instance_verdict
      verdict if entry.anchor_usable
    end

    # @note The answer is the instance's, so a run or a sweep asks once and counts it once.
    def instance_verdict
      verdict = resolver.resolve(root_namespace_id: nil)
      record_unknown_verdict(verdict) if verdict.unknown?
      verdict
    end
    strong_memoize_attr :instance_verdict

    # @note Off GitLab.com the license type decides the connection, and nothing checks that
    #   CustomersDot is reachable: an offline cloud license or a legacy license is disconnected.
    def disconnected_instance?
      return false if gitlab_com? || instance_license.nil?

      !instance_license.online_cloud_license?
    end

    def connected_instance?
      !!instance_license&.online_cloud_license?
    end

    def instance_license
      ::License.current
    end
    strong_memoize_attr :instance_license

    # @note The label carries a reason this code knows, or `other`, so a reason from CustomersDot
    #   that this code does not know adds no time series.
    def metric_block_reason(reason)
      return '' if reason.nil?
      return reason if METRIC_BLOCK_REASONS.include?(reason)

      'other'
    end

    def record_unknown_verdict(verdict)
      unknown_counter.increment(mode: mode.to_s, status: verdict.status.to_s,
        block_reason: metric_block_reason(verdict.block_reason))
      @alerting_faults += 1 if verdict.alerting?
    end

    def condition_call(entry, action)
      mapping = entry.mapping
      uuid = mapping.ar_namespace_id
      logger.info(log_data(mapping, message: 'billing state driver: condition call', action: action))

      case action
      when :suspend then client.suspend(uuid: uuid)
      when :unsuspend then client.unsuspend(uuid: uuid)
      when :limit_block then client.limit_block(uuid: uuid)
      when :unlimit_block then client.unlimit_block(uuid: uuid)
      end

      true
    rescue Client::Error => e
      record_failure(mapping, action, e)
      false
    end

    def record_failure(mapping, action, error)
      counts[:failed_call] += 1
      logger.warn(log_data(mapping,
        message: 'billing state driver: call failed',
        action: action,
        Labkit::Fields::HTTP_STATUS_CODE => error.status,
        Labkit::Fields::ERROR_MESSAGE => error.message,
        request_id: error.request_id))
    end

    # @note The driver acts for no user, so a log line names the organization and the namespace only.
    def log_data(mapping, **fields)
      {
        Labkit::Fields::CLASS_NAME => self.class.name,
        Labkit::Fields::GL_ORGANIZATION_ID => mapping.organization_id,
        ar_namespace_id: mapping.ar_namespace_id,
        mode: mode
      }.merge(fields)
    end

    def driver_enabled?(mapping)
      Feature.enabled?(:artifact_registry_billing_state_driver,
        ::Organizations::Organization.actor_from_id(mapping.organization_id))
    end

    # @note Off GitLab.com the instance is the unit the block acts on, so its flag takes no organization.
    def limit_block_enabled?(mapping)
      return usage_limit_enabled?(mapping) if gitlab_com?

      Feature.enabled?(:artifact_registry_instance_terms_block, :instance, type: :ops)
    end

    def usage_limit_enabled?(mapping)
      Feature.enabled?(:artifact_registry_usage_limit_block,
        ::Organizations::Organization.actor_from_id(mapping.organization_id))
    end

    def gitlab_com?
      ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
    end

    def today
      Time.current.utc.to_date
    end

    def registry_plan_uids
      ::GitlabSubscriptions::SystemDefined::Plan.uids_for_names(REGISTRY_PLANS)
    end
    strong_memoize_attr :registry_plan_uids

    # @note The service credential with no user: the driver acts for nobody.
    def client
      Client.new
    end
    strong_memoize_attr :client

    def resolver
      UsageLimitResolver.new
    end
    strong_memoize_attr :resolver

    def logger
      Logger.build
    end
    strong_memoize_attr :logger

    def run_counter
      ::Gitlab::Metrics.counter(:artifact_registry_billing_driver_runs_total,
        'Full runs of the Artifact Registry billing state driver, by whether a resolve answer ' \
          'counted toward the CustomersDot fault alert')
    end
    strong_memoize_attr :run_counter

    def unknown_counter
      ::Gitlab::Metrics.counter(:artifact_registry_billing_driver_resolve_unknown_total,
        'Resolve answers the billing state driver could not map to a usage-limit verdict')
    end
    strong_memoize_attr :unknown_counter
  end
end
