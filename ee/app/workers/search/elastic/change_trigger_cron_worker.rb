# frozen_string_literal: true

module Search
  module Elastic
    # Drains the rows Siphon's change_trigger consumer reports as changed, so writes that skip Rails callbacks
    # still reach Advanced Search. See https://gitlab.com/gitlab-org/gitlab/-/work_items/642614.
    class ChangeTriggerCronWorker
      include ApplicationWorker
      include Search::Worker
      prepend ::Geo::SkipSecondary

      # Changes span all organizations; the fan-out jobs it enqueues get their group's context.
      include CronjobQueue # rubocop:disable Scalability/CronWorkerContext -- see above

      MAX_RUNTIME = 45.seconds

      # The drain decides deletes and fan-out from what it reads, and a replica behind the change Siphon saw
      # would get them wrong. The bulk indexer that builds the documents still reads from replicas.
      data_consistency :always # rubocop:disable SidekiqLoadBalancing/WorkerDataConsistency -- see the comment above
      urgency :low
      defer_on_database_health_signal :gitlab_main
      idempotent!
      deduplicate :until_executed
      sidekiq_options retry: false # an unacknowledged batch is redelivered to the next run
      worker_has_external_dependencies!
      pause_control :advanced_search

      def perform
        return unless Feature.enabled?(:search_elastic_siphon_change_trigger, :instance)
        return unless ::Gitlab::CurrentSettings.elasticsearch_indexing?
        return unless ::Gitlab::Nats.configured?

        # A batch read while the cluster is down fails and still counts toward Queue::MAX_DELIVERIES, so an outage
        # would drop changes. Skipping the read leaves them waiting in the stream.
        unless ::Search::Elastic::Helper.default.ping?
          log_extra_metadata_on_done(:skipped, 'cluster_unreachable')
          return
        end

        ::Search::Elastic::ChangeTrigger::Stream.ensure!
        subscription = ::Search::Elastic::ChangeTrigger::Stream.subscribe
        drain(::Search::Elastic::ChangeTrigger::Queue.new(subscription))
        log_extra_metadata_on_done(:pending, ::Search::Elastic::ChangeTrigger::Stream.pending)
      rescue ::NATS::JetStream::Error::NotFound, ::Gitlab::Nats::Client::ConnectionError => e
        # Exit cleanly rather than raise, so a NATS outage doesn't fail a job every minute. The next run retries.
        log_extra_metadata_on_done(:skipped, e.class.name)
      ensure
        unsubscribe(subscription)
      end

      private

      def drain(queue)
        totals = Hash.new(0)
        limiter = ::Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
        service = ::Search::Elastic::ChangeTrigger::DrainService.new(queue: queue)

        loop do
          counts = service.execute.payload
          counts.each { |name, count| totals[name] += count }
          break if counts.empty? || limiter.over_time?
        end

        totals.each { |name, count| log_extra_metadata_on_done(name, count) }
      end

      # @note The client keeps one connection per process, so an abandoned subscription would leak on it.
      def unsubscribe(subscription)
        subscription&.unsubscribe
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e)
      end
    end
  end
end
