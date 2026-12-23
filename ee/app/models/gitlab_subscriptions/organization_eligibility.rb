# frozen_string_literal: true

module GitlabSubscriptions
  # Asks CustomersDot whether top-level groups on GitLab.com can be moved to, or linked with, an Organization.
  # The rules live on Result: callers use its predicates and never compare reason strings.
  module OrganizationEligibility
    BATCH_SIZE = 100

    # A cached answer can be this old and has no `sold_to_contact` (see `Result#cached?`).
    # Callers that act on an answer, such as linking a group, must pass `fresh: true`.
    CACHE_TTL = 8.hours

    NO_ACTIVE_SUBSCRIPTION = 'no_active_subscription'

    # Disqualifying reasons are part of the CustomersDot API contract.
    REASONS = [
      NO_ACTIVE_SUBSCRIPTION,
      'multiple_billing_accounts',
      'billing_account_licenses_other_entities',
      'shared_email_domain'
    ].freeze

    SELF_SERVE_LINK_REASONS = [NO_ACTIVE_SUBSCRIPTION].freeze

    class << self
      def for_namespace_ids(namespace_ids, fresh: false, **request_options)
        ids = namespace_ids.map(&:to_i).uniq.select(&:positive?)
        cached = fresh ? {} : cached_results(ids)

        fetched = ids.excluding(cached.keys).each_slice(BATCH_SIZE).each_with_object({}) do |batch, results|
          results.merge!(fetch(batch, request_options))
        end

        cache_results(fetched.values)

        ids.index_with { |id| cached[id] || fetched[id] }
      end

      private

      def cached_results(ids)
        entries = Rails.cache.read_multi(*ids.map { |id| cache_key(id) })

        ids.each_with_object({}) do |id, results|
          entry = entries[cache_key(id)]
          next unless entry

          results[id] = Result.new(
            namespace_id: id, eligible: entry[:eligible], reason: entry[:reason], sold_to_contact: nil,
            unavailable: false, cached: true
          )
        end
      end

      def cache_results(results)
        entries = results.reject(&:unavailable?).to_h do |result|
          [cache_key(result.namespace_id), { eligible: result.eligible, reason: result.reason }]
        end

        Rails.cache.write_multi(entries, expires_in: CACHE_TTL) if entries.any?
      end

      def cache_key(namespace_id)
        "gitlab_subscriptions:organization_eligibility:#{namespace_id}"
      end

      def fetch(namespace_ids, request_options)
        response = ::Gitlab::SubscriptionPortal::Client.organization_namespaces_eligibility(
          namespace_ids: namespace_ids, **request_options
        )
        entries = response[:data][:results] if response[:success] && response[:data].is_a?(Hash)

        unless entries.is_a?(Array)
          log_warning(
            'Unable to fetch organization eligibility from GitLab Customers App',
            namespace_ids: namespace_ids,
            ::Labkit::Fields::ERROR_MESSAGE => error_message(response)
          )

          return namespace_ids.index_with { |id| Result.unavailable(id) }
        end

        entries_by_id = entries.grep(Hash).index_by { |entry| entry['id'] }
        missing_ids = namespace_ids - entries_by_id.keys

        if missing_ids.any?
          log_warning('GitLab Customers App omitted namespaces from organization eligibility',
            namespace_ids: missing_ids)
        end

        results = namespace_ids.index_with do |id|
          entries_by_id.key?(id) ? build_result(id, entries_by_id[id]) : Result.unavailable(id)
        end

        log_unknown_reasons(results.values)
        results
      end

      # @note The same key must always carry the same type, so the Array of a 422 and the String of other failures
      #   are both logged as a String.
      def error_message(response)
        errors = response[:data][:errors] if response[:data].is_a?(Hash)

        Array.wrap(errors).join(', ').presence
      end

      def build_result(namespace_id, entry)
        Result.new(
          namespace_id: namespace_id,
          eligible: entry['eligible'] == true,
          reason: entry['disqualifying_reason'],
          sold_to_contact: entry['sold_to_contact'],
          unavailable: false,
          cached: false
        )
      end

      # @note One line per batch, so a new CustomersDot reason does not log once per namespace.
      def log_unknown_reasons(results)
        unknown = results.reject { |result| result.unavailable? || result.eligible || REASONS.include?(result.reason) }
        return if unknown.empty?

        log_warning(
          'Unknown organization eligibility reason from GitLab Customers App',
          namespace_ids: unknown.map(&:namespace_id),
          disqualifying_reasons: unknown.map { |result| result.reason.to_s }.uniq
        )
      end

      def log_warning(message, **details)
        ::Gitlab::AppLogger.warn({ ::Labkit::Fields::CLASS_NAME => name, message: message }.merge(details))
      end
    end
  end
end
