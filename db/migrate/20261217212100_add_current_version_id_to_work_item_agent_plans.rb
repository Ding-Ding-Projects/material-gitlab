# frozen_string_literal: true

class AddCurrentVersionIdToWorkItemAgentPlans < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :work_item_agent_plans, :current_version_id, :bigint
  end
end
