# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe BackfillAbuseReportUploadStatesAbuseReportId, migration: :gitlab_main_org,
  feature_category: :geo_replication do
  let(:organization) { table(:organizations).create!(name: 'organization', path: 'organization') }
  let(:user) do
    table(:users).create!(email: 'user@example.com', username: 'user', organization_id: organization.id,
      projects_limit: 10)
  end

  let(:states) { table(:abuse_report_upload_states) }
  let(:report) do
    table(:abuse_reports).create!(reporter_id: user.id, user_id: user.id, organization_id: organization.id)
  end

  let!(:state) { create_state(report) }

  it 'sets abuse_report_id from the upload' do
    expect { migrate! }.to change { state.reload.abuse_report_id }.from(nil).to(report.id)
  end

  def create_state(report)
    upload = table(:uploads, primary_key: :id).create!(size: 1, path: "uploads/#{report.id}",
      uploader: 'AttachmentUploader', model_type: 'AbuseReport', model_id: report.id,
      organization_id: organization.id)

    # Rows from before the trigger existed have no abuse_report_id.
    states.connection.execute('ALTER TABLE abuse_report_upload_states DISABLE TRIGGER USER')
    states.create!(abuse_report_upload_id: upload.id, organization_id: organization.id)
  ensure
    states.connection.execute('ALTER TABLE abuse_report_upload_states ENABLE TRIGGER USER')
  end
end
