# frozen_string_literal: true

class AddKindToMobileDevicePushSubscriptions < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    # 0: the device token alert and badge pushes go to; 1: a WidgetKit push
    # token, which only takes the widget reload push.
    add_column :mobile_device_push_subscriptions, :kind, :smallint, default: 0, null: false
  end
end
