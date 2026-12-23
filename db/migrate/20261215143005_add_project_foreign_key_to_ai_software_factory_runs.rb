# frozen_string_literal: true

class AddProjectForeignKeyToAiSoftwareFactoryRuns < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_software_factory_runs, :projects, column: :project_id, on_delete: :cascade
  end

  # @note Reversibility tested by the db:rollback CI job, which rolls back all migrations and re-applies them.
  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_software_factory_runs, :projects, column: :project_id
    end
  end
end
