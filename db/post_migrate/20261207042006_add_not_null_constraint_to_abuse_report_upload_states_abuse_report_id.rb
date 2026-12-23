# frozen_string_literal: true

class AddNotNullConstraintToAbuseReportUploadStatesAbuseReportId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_not_null_constraint :abuse_report_upload_states, :abuse_report_id
  end

  def down
    remove_not_null_constraint :abuse_report_upload_states, :abuse_report_id
  end
end
