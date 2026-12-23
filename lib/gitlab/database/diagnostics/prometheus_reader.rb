# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      # Reads from a Prometheus server within one time budget that every read shares. Each read gets what is
      # left of the budget as its timeout and is not retried, so a server that never answers costs the budget
      # once. A server that answers slowly can overrun it: Net::HTTP times out each socket read on its own, and
      # gitlab-http's total timeout only starts at the first body fragment.
      class PrometheusReader
        include ::Gitlab::Utils::StrongMemoize

        BudgetExceededError = Class.new(::Gitlab::PrometheusClient::Error)

        REASON_TOO_SLOW = 'too_slow'
        REASON_UNREACHABLE = 'prometheus_unreachable'
        REASON_REFUSED = 'prometheus_refused'
        REASON_QUERY_FAILED = 'prometheus_query_failed'

        # The value HealthStatus::Indicators::PgbouncerSaturation uses, which reads the same exporter metrics.
        OPEN_TIMEOUT_SECONDS = 2

        attr_reader :budget_seconds

        def initialize(url, budget_seconds:)
          @url = url
          @budget_seconds = budget_seconds
        end

        def query(query, time:)
          rows = read { client.query(query, time: time) }

          Array(rows).filter_map do |row|
            value = sample(row['value'].last)
            [row['metric'], value] if value
          end
        end

        def query_range(query, start_time:, end_time:, step:)
          rows = read { client.query_range(query, start_time: start_time, end_time: end_time, step: step) }

          Array(rows).filter_map do |row|
            points = row['values'].filter_map do |timestamp, value|
              value = sample(value)
              [timestamp.to_i, value] if value
            end

            [row['metric'], points] if points.any?
          end
        end

        # @note A read that times out at the end of the budget fails as a connection error, so the clock, not
        #   the error, tells a slow Prometheus from one GitLab cannot reach. An HTTP 422 is Prometheus failing to
        #   run a query it accepted.
        def failure(error)
          case error
          when BudgetExceededError
            { reason: REASON_TOO_SLOW }
          when ::Gitlab::PrometheusClient::ConnectionError
            { reason: exhausted? ? REASON_TOO_SLOW : REASON_UNREACHABLE }
          when ::Gitlab::PrometheusClient::QueryError
            { reason: REASON_QUERY_FAILED }
          else
            status = error.message[/\A(\d{3}) - /, 1]&.to_i
            status == 422 ? { reason: REASON_QUERY_FAILED } : { reason: REASON_REFUSED, http_status: status }
          end
        end

        def exhausted?
          monotonic_time >= deadline
        end

        private

        attr_reader :url

        # @note Gitlab::HTTP reads application settings, which every request loads before its action. Loading them
        #   before the budget starts does the same in Sidekiq and the rake task, so a slow database is not reported
        #   as a slow Prometheus.
        def deadline
          ::Gitlab::CurrentSettings.current_application_settings
          monotonic_time + budget_seconds
        end
        strong_memoize_attr :deadline

        # @note URI::InvalidURIError quotes the address, which can hold a password.
        def read
          yield
        rescue ::URI::InvalidURIError
          raise ::Gitlab::PrometheusClient::ConnectionError, 'The Prometheus address is not valid in a URL', cause: nil
        end

        def client
          remaining = deadline - monotonic_time
          raise BudgetExceededError, "Prometheus reads took over #{budget_seconds} s" unless remaining > 0

          ::Gitlab::PrometheusClient.new(url, allow_local_requests: true, max_retries: 0,
            timeout: remaining, open_timeout: [OPEN_TIMEOUT_SECONDS, remaining].min)
        end

        # @note Prometheus sends NaN, +Inf and -Inf as strings, which to_f reads as 0 and Float rejects, so they are
        #   dropped. A query that divides by a limit has to filter out a zero limit, because a dropped +Inf would
        #   hide a full pool.
        def sample(value)
          Float(value, exception: false)
        end

        def monotonic_time
          ::Gitlab::Metrics::System.monotonic_time
        end
      end
    end
  end
end
