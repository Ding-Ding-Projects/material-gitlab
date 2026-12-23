# frozen_string_literal: true

module Gitlab
  module MobilePush
    # The WidgetKit push: tells the mobile app's Home Screen and Lock Screen
    # widgets that what they show has changed. It carries no content at all
    # (ApnsClient#build_widget_reload): iOS reloads the widgets' timelines,
    # and each widget reads what it shows itself.
    # Sent by Notifications::MobilePush::SendWidgetReloadService to `widgets`
    # subscriptions only.
    class WidgetReloadPayload
      def initialize(user)
        @user = user
      end

      # @note One reload replaces an undelivered earlier one for the same user.
      def collapse_id
        "widgets-#{user.id}"
      end

      private

      attr_reader :user
    end
  end
end
