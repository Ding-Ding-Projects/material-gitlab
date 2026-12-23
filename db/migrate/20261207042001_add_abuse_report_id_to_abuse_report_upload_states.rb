# frozen_string_literal: true

class AddAbuseReportIdToAbuseReportUploadStates < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :abuse_report_upload_states, :abuse_report_id, :bigint
  end
end
