# frozen_string_literal: true

module Gitlab
  module Graphql
    module Subscriptions
      # `outcome` is `sent` when the update reached the subscriber, `skipped` when it did not, for example when
      # `#update` returned `NO_UPDATE`, and `failed` when it raised. A skipped update still loaded the record and ran
      # `#authorized?`.
      # `coalescing` is how the update came to run: `none` when the coalescer does not apply, `run` and `overflow`
      # when it let the update run at once, `flushed` when it ran the newest update of a burst, and `error` when it
      # raised. An update that the coalescer merged never runs, so it is not measured.
      module UpdateDurations
        BUCKETS = [0.001, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5].freeze

        def self.measure(subscription, coalescing)
          start = ::Gitlab::Metrics::System.monotonic_time
          outcome = 'failed'
          result = yield
          outcome = result.nil? ? 'skipped' : 'sent'
          result
        ensure
          histogram.observe(
            { subscription: subscription.to_s.underscore, coalescing: coalescing.to_s, outcome: outcome },
            ::Gitlab::Metrics::System.monotonic_time - start
          )
        end

        def self.histogram
          @histogram ||= Gitlab::Metrics.histogram(
            :gitlab_graphql_subscription_update_duration_seconds,
            'Duration of each GraphQL subscription update on the websocket nodes, by how it ran and if it was sent',
            {},
            BUCKETS
          )
        end
        private_class_method :histogram
      end
    end
  end
end
