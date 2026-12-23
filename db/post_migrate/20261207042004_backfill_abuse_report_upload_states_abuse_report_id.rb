# frozen_string_literal: true

class BackfillAbuseReportUploadStatesAbuseReportId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org
  milestone '19.8'

  BATCH_SIZE = 1000

  def up
    define_batchable_model(:abuse_report_upload_states).each_batch(of: BATCH_SIZE) do |batch|
      batch.where(abuse_report_id: nil).update_all(<<~SQL)
        abuse_report_id = (
          SELECT model_id FROM abuse_report_uploads
          WHERE abuse_report_uploads.id = abuse_report_upload_states.abuse_report_upload_id
        )
      SQL
    end
  end

  def down
    # no-op
  end
end
