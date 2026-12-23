# frozen_string_literal: true

class CreateWorkItemAgentPlanVersions < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :work_item_agent_plan_versions do |t|
      t.bigint :work_item_id, null: false
      t.bigint :namespace_id, null: false
      t.bigint :author_id
      t.bigint :workflow_id
      t.datetime_with_timezone :created_at, null: false
      t.integer :content_file_store, limit: 2, null: false, default: 1
      t.text :content_file, limit: 255

      t.index [:work_item_id, :id], unique: true
      t.index :namespace_id
      t.index :author_id
      t.index :workflow_id
    end
  end
end
