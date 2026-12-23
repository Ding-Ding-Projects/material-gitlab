# frozen_string_literal: true

module ArtifactRegistry
  # Reads the administrator IDs itself and memoizes them, so a run reads them once.
  class PlanLapseNotices
    include Gitlab::Utils::StrongMemoize

    STATUSES_WITHOUT_NOTICE_EMAIL = %w[deleted purged].freeze
    private_constant :STATUSES_WITHOUT_NOTICE_EMAIL

    # @note Listed here so the class owns the counter names, and the counts it returns carry every key.
    COUNTERS = %i[notice_without_recipients failed_notice_email].freeze

    # @note The status list is private, so every reader of the rule decides through this one predicate.
    def self.sends_notice_email?(status)
      STATUSES_WITHOUT_NOTICE_EMAIL.exclude?(status)
    end

    def initialize
      @counts = COUNTERS.index_with(0)
    end

    attr_reader :counts

    def send_lapse(mapping:, status:, payer:, suspension_date:)
      deliver_notice(:lapse, mapping: mapping, status: status, payer: payer) do |user_id|
        ::Notify.artifact_registry_plan_lapsed_email(mapping.organization_id, user_id, suspension_date, payer&.id)
      end
    end

    def send_suspension(mapping:, status:, payer:)
      deliver_notice(:suspension, mapping: mapping, status: status, payer: payer) do |user_id|
        ::Notify.artifact_registry_suspended_email(mapping.organization_id, user_id, payer&.id)
      end
    end

    private

    # @note A notice counts as sent once one email is queued, so a failing recipient never repeats it to the
    #   others. With no recipient left it counts as sent too, so the suspension date still advances.
    def deliver_notice(notice, mapping:, status:, payer:, &mail)
      return true unless self.class.sends_notice_email?(status)

      recipient_ids = notice_recipient_ids(payer: payer)
      if recipient_ids.empty?
        counts[:notice_without_recipients] += 1
        return true
      end

      queued = recipient_ids.map { |user_id| queue_notice_email(notice, user_id, mapping: mapping, &mail) }
      queued.any?
    end

    def queue_notice_email(notice, user_id, mapping:)
      return true if yield(user_id).deliver_later

      record_failed_notice_email(notice, user_id, mapping: mapping,
        error_message: 'the queue refused the mail delivery job')
    rescue ::Redis::BaseError, ::RedisClient::Error, ::ConnectionPool::TimeoutError => e
      ::Gitlab::ErrorTracking.track_exception(e,
        log_data(mapping: mapping, notice: notice, recipient_user_id: user_id))
      record_failed_notice_email(notice, user_id, mapping: mapping, error_message: e.message)
    end

    # @note The next run retries this recipient only when every email of the notice failed to queue.
    def record_failed_notice_email(notice, user_id, mapping:, error_message:)
      counts[:failed_notice_email] += 1
      logger.warn(log_data(mapping: mapping,
        message: 'billing state driver: notice email failed to queue',
        notice: notice,
        recipient_user_id: user_id,
        Labkit::Fields::ERROR_MESSAGE => error_message))
      false
    end

    # @note Group#owners keeps an owner whose membership awaits a seat or has expired but is not purged yet,
    #   so the membership state and expiry are filtered here.
    def notice_recipient_ids(payer:)
      return instance_administrator_ids unless payer

      payer.owners.merge(::Member.active_state.not_expired).active.human.pluck_primary_key
    end

    # @note Off GitLab.com the administrators hold the license, so they get the notices. Service users and
    #   bots hold no license and read no email.
    def instance_administrator_ids
      ::User.admins.active.human.pluck_primary_key
    end
    strong_memoize_attr :instance_administrator_ids

    # @note The notices act for no user, so a log line names the organization and the namespace only.
    def log_data(mapping:, **fields)
      {
        Labkit::Fields::CLASS_NAME => self.class.name,
        Labkit::Fields::GL_ORGANIZATION_ID => mapping.organization_id,
        ar_namespace_id: mapping.ar_namespace_id
      }.merge(fields)
    end

    def logger
      Logger.build
    end
    strong_memoize_attr :logger
  end
end
