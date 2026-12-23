# frozen_string_literal: true

class AddFkAiSettingsClaudeOauthApplicationId < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  def up
    # rubocop:disable Migration/ForeignKeysToDestroyServiceTables -- ON DELETE SET NULL only clears the setting;
    # listed in spec/support/database/destroy_service_foreign_keys_todo.yml
    add_concurrent_foreign_key :ai_settings, :oauth_applications,
      column: :claude_oauth_application_id, on_delete: :nullify
    # rubocop:enable Migration/ForeignKeysToDestroyServiceTables
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_settings, :oauth_applications,
        column: :claude_oauth_application_id
    end
  end
end
