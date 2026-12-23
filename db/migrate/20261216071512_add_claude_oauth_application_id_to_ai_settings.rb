# frozen_string_literal: true

class AddClaudeOauthApplicationIdToAiSettings < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :ai_settings, :claude_oauth_application_id, :bigint
  end
end
