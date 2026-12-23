# frozen_string_literal: true

class AddGlabRunningIndexToAiGovernanceSessions < Gitlab::Database::Migration[2.4]
  milestone '19.8'
  disable_ddl_transaction!

  INDEX_NAME = 'index_ai_governance_sessions_on_updated_at_glab_running'
  # Only running glab sessions are candidates for the stale-session sweep.
  CONDITION = 'source = 2 AND status = 1'

  def up
    add_concurrent_index :ai_governance_sessions, %i[updated_at id], where: CONDITION, name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :ai_governance_sessions, INDEX_NAME
  end
end
