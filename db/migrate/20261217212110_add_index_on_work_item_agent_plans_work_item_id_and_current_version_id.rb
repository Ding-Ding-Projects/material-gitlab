# frozen_string_literal: true

class AddIndexOnWorkItemAgentPlansWorkItemIdAndCurrentVersionId < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  INDEX_NAME = 'index_work_item_agent_plans_on_work_item_id_current_version'

  def up
    add_concurrent_index :work_item_agent_plans, [:work_item_id, :current_version_id], name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :work_item_agent_plans, INDEX_NAME
  end
end
