# frozen_string_literal: true

class AddTransientFailureStateToAiFlowSchedules < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :ai_flow_schedules, :failing_since, :datetime_with_timezone, null: true
    add_column :ai_flow_schedules, :consecutive_transient_failure_count, :smallint, null: false, default: 0
  end
end
