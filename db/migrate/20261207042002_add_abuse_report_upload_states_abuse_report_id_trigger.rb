# frozen_string_literal: true

class AddAbuseReportUploadStatesAbuseReportIdTrigger < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  TRIGGER_OPTIONS = {
    table: :abuse_report_upload_states,
    sharding_key: :abuse_report_id,
    parent_table: :abuse_report_uploads,
    parent_sharding_key: :model_id,
    foreign_key: :abuse_report_upload_id
  }.freeze

  def up
    install_sharding_key_assignment_trigger(**TRIGGER_OPTIONS)
  end

  def down
    remove_sharding_key_assignment_trigger(**TRIGGER_OPTIONS)
  end
end
