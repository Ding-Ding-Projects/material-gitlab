# frozen_string_literal: true

module Gitlab
  module RateLimit
    # labkit says `generation` must not do I/O, but this one reads the flag and may
    # start or stop the refresh thread on purpose, like `rules_from_file?` in limiters.rb.
    class RuleStore
      include ::Labkit::RateLimit::RuleStore

      attr_reader :redis_store

      def initialize(redis: ::Gitlab::Redis::RateLimiting, refresh_interval: 30)
        @redis_store = ::Labkit::RateLimit::RedisRuleStore.new(
          redis: redis, refresh_interval: refresh_interval, logger: ::Gitlab::AppLogger
        )
        @memory_store = ::Labkit::RateLimit::MemoryRuleStore.new
        @refresh_lock = Mutex.new
      end

      def publish(request)
        current.publish(request)
      end

      def override_rules(name)
        current.override_rules(name)
      end

      def default_rules(name)
        current.default_rules(name)
      end

      # @note The low bit says which store answered, so a flag change is a new
      #   generation and every limiter reads its rules again.
      def generation
        unless enabled?
          stop_refresh
          return memory_store.generation << 1
        end

        start_refresh
        (redis_store.generation << 1) | 1
      end

      private

      attr_reader :memory_store

      def current
        enabled? ? redis_store : memory_store
      end

      # @note Only a process that serves requests or jobs polls Redis. A console or
      #   a rake task reads the store when it publishes.
      def start_refresh
        return if @refresh_started
        return unless ::Gitlab::Runtime.application?

        @refresh_lock.synchronize do
          # A stop in progress holds labkit's refresher mutex until its join ends.
          next if @refresh_started || @stopper&.alive?

          redis_store.start
          @refresh_started = true
        end
      end

      # @note Turning the flag off must also end the Redis polling, or it runs until restart.
      #   labkit's stop joins the refresh thread, which waits for a refresh in progress, so
      #   it runs in its own thread and a request never waits for it.
      def stop_refresh
        return unless @refresh_started

        @refresh_lock.synchronize do
          next unless @refresh_started

          @stopper = Thread.new { redis_store.stop }
          @refresh_started = false
        end
      end

      def enabled?
        ::Gitlab::SafeRequestStore.fetch(:rate_limit_rule_store) do
          ::Feature.enabled?(:rate_limit_rule_store, :instance)
        end
      end
    end
  end
end
