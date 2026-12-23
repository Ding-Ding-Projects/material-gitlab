# frozen_string_literal: true

class AddIndexToAbuseReportUploadStatesAbuseReportId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = :index_abuse_report_upload_states_on_abuse_report_id

  def up
    add_concurrent_index :abuse_report_upload_states, :abuse_report_id, name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :abuse_report_upload_states, INDEX_NAME
  end
end
