# frozen_string_literal: true

class AddWorkItemAgentPlanVersionsNamespaceForeignKey < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  def up
    add_concurrent_foreign_key :work_item_agent_plan_versions, :namespaces,
      column: :namespace_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :work_item_agent_plan_versions, column: :namespace_id
    end
  end
end
