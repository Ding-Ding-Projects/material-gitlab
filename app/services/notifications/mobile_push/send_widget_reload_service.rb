# frozen_string_literal: true

module Notifications
  module MobilePush
    # Sends the widget reload push (Gitlab::MobilePush::WidgetReloadPayload)
    # to every WidgetKit push token one user registered: what
    # Todos::WidgetReloadWorker runs. Evicts dead tokens as the other pushes
    # do and returns per-outcome tallies in the ServiceResponse payload.
    # Working hours do not hold it back: it shows nothing and makes no sound.
    class SendWidgetReloadService
      def initialize(user_id)
        @user_id = user_id
      end

      def execute
        @results = Hash.new(0)
        @apns_results = Hash.new(0)

        subscriptions = deliverable_subscriptions(User.find_by_id(user_id))
        deliver(subscriptions) if subscriptions.any?

        ServiceResponse.success(payload: {
          subscription_count: subscriptions.size,
          results: @results,
          apns_results: @apns_results
        })
      ensure
        @sender&.close
      end

      private

      attr_reader :user_id

      def deliverable_subscriptions(user)
        return skip(:skipped_user_inactive) unless user&.active?

        subscriptions = ::Gitlab::MobilePush::Recipient.new(user).widget_subscriptions
        return skip(:skipped_no_subscription) if subscriptions.empty?

        subscriptions
      end

      def skip(outcome)
        record_outcome(outcome)
        []
      end

      def deliver(subscriptions)
        payload = ::Gitlab::MobilePush::WidgetReloadPayload.new(subscriptions.first.user)

        results = sender.deliver(subscriptions) { payload }
        results.each { |result| @apns_results[result.to_s] += 1 }

        @results[results.include?(:delivered) ? 'delivered' : results.first.to_s] += 1
      end

      def sender
        @sender ||= ::Gitlab::MobilePush::Sender.new(counter)
      end

      def record_outcome(outcome)
        counter.increment(result: outcome.to_s)
        @results[outcome.to_s] += 1
      end

      def counter
        @counter ||= Gitlab::Metrics.counter(
          :mobile_push_widget_reloads_total,
          'Count of mobile push widget reload processing outcomes'
        )
      end
    end
  end
end
