# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::RemoveStaleMergeScheduleService, :freeze_time, feature_category: :code_review_workflow do
  let(:merge_request) { create(:merge_request, :closed) }
  let(:merge_after) { 8.days.ago }
  let(:merge_before) { nil }

  let!(:schedule) do
    create(:merge_request_merge_schedule, merge_request: merge_request, merge_after: merge_after,
      merge_before: merge_before)
  end

  subject(:execute) { described_class.new(schedule).execute }

  it 'removes the schedule and adds a system note by the automation bot', :aggregate_failures do
    expect(execute).to be_success
    expect(MergeRequests::MergeSchedule.for_merge_request(merge_request)).not_to exist
    expect(merge_request.notes.system.sole).to have_attributes(
      author: Users::Internal.in_organization(merge_request.project.organization_id).automation_bot,
      note: 'removed the merge schedule because its date passed more than a week ago'
    )
  end

  it 'keeps the stale schedule of another closed merge request' do
    other_schedule = create(:merge_request_merge_schedule, merge_request: create(:merge_request, :closed),
      merge_after: merge_after)

    execute

    expect(MergeRequests::MergeSchedule.for_merge_request(other_schedule.merge_request)).to exist
  end

  it 'logs the removed start time so it can be restored' do
    expect(Gitlab::AppJsonLogger).to receive(:info).with(
      message: 'Removed stale merge schedule',
      Labkit::Fields::CLASS_NAME => described_class.name,
      merge_request_id: merge_request.id,
      Labkit::Fields::GL_PROJECT_ID => merge_request.target_project_id,
      merge_after: merge_after
    )

    execute
  end

  shared_examples 'keeps the schedule' do
    it 'returns an error, adds no note and logs nothing', :aggregate_failures do
      expect(Gitlab::AppJsonLogger).not_to receive(:info).with(hash_including(message: 'Removed stale merge schedule'))

      expect(execute).to be_error
      expect(execute.reason).to eq(:not_stale)
      expect(MergeRequests::MergeSchedule.for_merge_request(merge_request)).to exist
      expect(merge_request.notes).to be_empty
    end
  end

  context 'when the merge request is open' do
    let(:merge_request) { create(:merge_request) }

    it_behaves_like 'keeps the schedule'
  end

  context 'when the schedule started less than a week ago' do
    let(:merge_after) { 6.days.ago }

    it_behaves_like 'keeps the schedule'
  end

  context 'when the schedule has an end time' do
    let(:merge_before) { 1.day.from_now }

    it_behaves_like 'keeps the schedule'
  end

  context 'when the schedule was removed after it was loaded' do
    before do
      MergeRequests::MergeSchedule.for_merge_request(merge_request).delete_all
    end

    it 'returns an error and adds no note', :aggregate_failures do
      expect(execute.reason).to eq(:not_stale)
      expect(merge_request.notes).to be_empty
    end
  end

  context 'when adding the note raises' do
    before do
      allow(SystemNoteService).to receive(:remove_stale_merge_schedule).and_raise(ActiveRecord::StatementInvalid)
    end

    it 'keeps the schedule', :aggregate_failures do
      expect { execute }.to raise_error(ActiveRecord::StatementInvalid)
      expect(MergeRequests::MergeSchedule.for_merge_request(merge_request)).to exist
    end
  end

  context 'when the note is not saved' do
    before do
      allow(SystemNoteService).to receive(:remove_stale_merge_schedule).and_return(Note.new)
    end

    it 'keeps the schedule, returns an error and logs nothing', :aggregate_failures do
      expect(Gitlab::AppJsonLogger).not_to receive(:info).with(hash_including(message: 'Removed stale merge schedule'))

      expect(execute).to be_error
      expect(execute.reason).to eq(:note_not_saved)
      expect(MergeRequests::MergeSchedule.for_merge_request(merge_request)).to exist
    end
  end
end
