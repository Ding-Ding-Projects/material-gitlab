# frozen_string_literal: true

class CreateAiSoftwareFactoryRuns < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :ai_software_factory_runs do |t|
      t.bigint :project_id, null: false, index: { name: 'index_ai_software_factory_runs_on_project_id' }
      t.bigint :user_id, index: { name: 'index_ai_software_factory_runs_on_user_id' }
      t.bigint :ai_catalog_item_version_id,
        index: { name: 'index_ai_software_factory_runs_on_catalog_item_version_id' }
      t.timestamps_with_timezone null: false
      t.integer :factory_definition_version, limit: 2
    end
  end
end
