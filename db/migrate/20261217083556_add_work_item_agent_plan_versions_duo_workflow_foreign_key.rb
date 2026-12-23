# frozen_string_literal: true

class AddWorkItemAgentPlanVersionsDuoWorkflowForeignKey < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  def up
    add_concurrent_foreign_key :work_item_agent_plan_versions, :duo_workflows_workflows,
      column: :workflow_id, on_delete: :nullify
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :work_item_agent_plan_versions, column: :workflow_id
    end
  end
end
