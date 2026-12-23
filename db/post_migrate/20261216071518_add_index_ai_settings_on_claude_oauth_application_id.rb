# frozen_string_literal: true

class AddIndexAiSettingsOnClaudeOauthApplicationId < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  INDEX_NAME = 'index_ai_settings_on_claude_oauth_application_id'

  def up
    add_concurrent_index :ai_settings, :claude_oauth_application_id, name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :ai_settings, INDEX_NAME
  end
end
