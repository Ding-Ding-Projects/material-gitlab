# frozen_string_literal: true

module GitlabSubscriptions
  module OrganizationEligibility
    # Unavailable when CustomersDot could not answer for the namespace. Every rule is then false.
    # Cached when the answer comes from the cache. A cached result never carries `sold_to_contact`, so a nil
    # contact on it means the contact is unknown, not that CustomersDot has none.
    class Result < Data.define(:namespace_id, :eligible, :reason, :sold_to_contact, :unavailable, :cached)
      def self.unavailable(namespace_id)
        new(namespace_id: namespace_id, eligible: false, reason: nil, sold_to_contact: nil, unavailable: true,
          cached: false)
      end

      def unavailable?
        unavailable
      end

      def cached?
        cached
      end

      def automatic_link?
        !unavailable? && eligible
      end

      def self_serve_link?
        return false if unavailable?

        eligible || SELF_SERVE_LINK_REASONS.include?(reason)
      end
    end
  end
end
