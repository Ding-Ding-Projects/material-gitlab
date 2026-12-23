# frozen_string_literal: true

class AddAbuseReportsForeignKeyToAbuseReportUploadStates < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :abuse_report_upload_states, :abuse_reports, column: :abuse_report_id,
      on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :abuse_report_upload_states, column: :abuse_report_id
    end
  end
end
