# frozen_string_literal: true

class AddUserForeignKeyToAiSoftwareFactoryRuns < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    # rubocop:disable Migration/ForeignKeysToDestroyServiceTables -- recorded in
    # spec/support/database/destroy_service_foreign_keys_todo.yml
    add_concurrent_foreign_key :ai_software_factory_runs, :users, column: :user_id, on_delete: :nullify
    # rubocop:enable Migration/ForeignKeysToDestroyServiceTables
  end

  # @note Reversibility tested by the db:rollback CI job, which rolls back all migrations and re-applies them.
  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_software_factory_runs, :users, column: :user_id
    end
  end
end
