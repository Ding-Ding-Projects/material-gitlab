# frozen_string_literal: true

class AddCatalogItemVersionForeignKeyToAiSoftwareFactoryRuns < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_software_factory_runs, :ai_catalog_item_versions,
      column: :ai_catalog_item_version_id, on_delete: :nullify
  end

  # @note Reversibility tested by the db:rollback CI job, which rolls back all migrations and re-applies them.
  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_software_factory_runs, :ai_catalog_item_versions,
        column: :ai_catalog_item_version_id
    end
  end
end
