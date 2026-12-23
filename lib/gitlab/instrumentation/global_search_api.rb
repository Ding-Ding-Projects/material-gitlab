# frozen_string_literal: true

module Gitlab
  module Instrumentation
    class GlobalSearchApi
      TYPE = 'meta.search.type'
      LEVEL = 'meta.search.level'
      SCOPE = 'meta.search.scope'
      SEARCH_DURATION_S = :global_search_duration_s
      FALLBACK_REASON = 'meta.search.fallback_reason'

      def self.get_type
        ::Gitlab::SafeRequestStore[TYPE]
      end

      def self.get_level
        ::Gitlab::SafeRequestStore[LEVEL]
      end

      def self.get_scope
        ::Gitlab::SafeRequestStore[SCOPE]
      end

      def self.get_search_duration_s
        ::Gitlab::SafeRequestStore[SEARCH_DURATION_S]
      end

      def self.get_fallback_reason
        ::Gitlab::SafeRequestStore[FALLBACK_REASON]
      end

      def self.payload
        {
          TYPE => get_type,
          LEVEL => get_level,
          SCOPE => get_scope,
          SEARCH_DURATION_S => get_search_duration_s,
          FALLBACK_REASON => get_fallback_reason
        }.compact
      end

      def self.set_information(type:, level:, scope:, search_duration_s:)
        if ::Gitlab::SafeRequestStore.active?
          ::Gitlab::SafeRequestStore[TYPE] = type
          ::Gitlab::SafeRequestStore[LEVEL] = level
          ::Gitlab::SafeRequestStore[SCOPE] = scope
          ::Gitlab::SafeRequestStore[SEARCH_DURATION_S] = search_duration_s
        end
      end

      # @note Set where a finder gives up on Elasticsearch, so the log says which of the
      #   decline branches a request took. Every one of them falls through to PostgreSQL.
      def self.set_fallback_reason(reason)
        return unless ::Gitlab::SafeRequestStore.active?

        ::Gitlab::SafeRequestStore[FALLBACK_REASON] = reason
      end
    end
  end
end
