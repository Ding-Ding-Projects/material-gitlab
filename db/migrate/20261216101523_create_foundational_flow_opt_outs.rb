# frozen_string_literal: true

class CreateFoundationalFlowOptOuts < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :foundational_flow_opt_outs do |t|
      t.bigint :project_id, null: false
      t.bigint :catalog_item_id, null: false
      t.datetime_with_timezone :created_at, null: false

      # Also serves the project_id foreign key, so it needs no index of its own.
      t.index [:project_id, :catalog_item_id], unique: true,
        name: 'idx_foundational_flow_opt_outs_on_project_and_catalog_item'
      t.index :catalog_item_id, name: 'idx_foundational_flow_opt_outs_on_catalog_item_id'
    end
  end
end
