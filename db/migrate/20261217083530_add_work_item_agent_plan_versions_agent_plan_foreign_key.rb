# frozen_string_literal: true

class AddWorkItemAgentPlanVersionsAgentPlanForeignKey < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  def up
    add_concurrent_foreign_key :work_item_agent_plan_versions, :work_item_agent_plans,
      column: :work_item_id, on_delete: :cascade, target_column: :work_item_id
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :work_item_agent_plan_versions, column: :work_item_id
    end
  end
end
