# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::ProcessScheduledMergeWorker, :sidekiq_inline, feature_category: :code_review_workflow do
  include ExclusiveLeaseHelpers

  subject(:perform) { described_class.new.perform }

  let_it_be(:user) { create(:user) }

  let!(:scheduled_mr) do
    create(
      :merge_request, :skip_diff_creation, :unique_branches,
      author: user, merge_user: user, auto_merge_enabled: true
    ).tap do |mr|
      create(:merge_request_merge_schedule, merge_request: mr, merge_after: 1.minute.ago)
    end
  end

  context 'when max retry attempts reach' do
    let!(:lease) { stub_exclusive_lease_taken(described_class.name.underscore) }

    it 'raises an error' do
      expect(lease).to receive(:try_obtain).exactly(described_class::LOCK_RETRY + 1).times
      expect { perform }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)
    end
  end

  context 'with merge_before filter' do
    let!(:mr_with_elapsed_merge_before) do
      create(
        :merge_request, :skip_diff_creation, :unique_branches,
        author: user, merge_user: user, auto_merge_enabled: true
      ).tap do |mr|
        create(:merge_request_merge_schedule, merge_request: mr, merge_after: 2.minutes.ago, merge_before: 1.minute.ago)
      end
    end

    let!(:mr_with_nil_merge_before) do
      create(
        :merge_request, :skip_diff_creation, :unique_branches,
        author: user, merge_user: user, auto_merge_enabled: true
      ).tap do |mr|
        create(:merge_request_merge_schedule, merge_request: mr, merge_after: 1.minute.ago, merge_before: nil)
      end
    end

    let!(:mr_within_merge_window) do
      create(
        :merge_request, :skip_diff_creation, :unique_branches,
        author: user, merge_user: user, auto_merge_enabled: true
      ).tap do |mr|
        create(
          :merge_request_merge_schedule,
          merge_request: mr,
          merge_after: 2.minutes.ago,
          merge_before: 1.minute.from_now
        )
      end
    end

    it 'does not enqueue a merge request whose merge_before has elapsed' do
      expect(AutoMergeProcessWorker).not_to receive(:bulk_perform_in).with(
        anything, include([{ 'merge_request_id' => mr_with_elapsed_merge_before.id }])
      )

      perform
    end

    it 'enqueues a merge request with a nil merge_before' do
      expect(AutoMergeProcessWorker).to receive(:bulk_perform_in).with(
        anything, include([{ 'merge_request_id' => mr_with_nil_merge_before.id }])
      )

      perform
    end

    it 'enqueues a merge request within the merge window' do
      expect(AutoMergeProcessWorker).to receive(:bulk_perform_in).with(
        anything, include([{ 'merge_request_id' => mr_within_merge_window.id }])
      )

      perform
    end
  end

  context 'with stale schedules of closed merge requests' do
    def create_mr_with_schedule(*traits, **schedule_attrs)
      create(:merge_request, *traits, :skip_diff_creation, :unique_branches, author: user).tap do |mr|
        create(:merge_request_merge_schedule, merge_request: mr, **schedule_attrs)
      end
    end

    let!(:stale_closed_mr) { create_mr_with_schedule(:closed, merge_after: 9.days.ago) }
    let!(:other_stale_closed_mr) { create_mr_with_schedule(:closed, merge_after: 8.days.ago) }
    let!(:recent_closed_mr) { create_mr_with_schedule(:closed, merge_after: 6.days.ago) }
    let!(:stale_closed_mr_within_window) do
      create_mr_with_schedule(:closed, merge_after: 9.days.ago, merge_before: 1.day.from_now)
    end

    let!(:stale_open_mr) { create_mr_with_schedule(merge_after: 9.days.ago) }

    let(:automation_bot) { Users::Internal.in_organization(stale_closed_mr.project.organization_id).automation_bot }

    it 'removes only stale schedules of closed merge requests without an end time', :aggregate_failures do
      expect { perform }.to change { MergeRequests::MergeSchedule.count }.by(-2)

      expect(MergeRequests::MergeSchedule.pluck(:merge_request_id)).to contain_exactly(
        scheduled_mr.id, recent_closed_mr.id, stale_closed_mr_within_window.id, stale_open_mr.id
      )
    end

    it 'adds a system note by the automation bot to each merge request it changes', :aggregate_failures do
      perform

      [stale_closed_mr, other_stale_closed_mr].each do |mr|
        expect(mr.notes.system.sole).to have_attributes(
          author: automation_bot,
          note: 'removed the merge schedule because its date passed more than a week ago'
        )
      end

      expect(Note.where(noteable: [recent_closed_mr, stale_closed_mr_within_window, stale_open_mr])).to be_empty
    end

    it 'logs the number of removed schedules' do
      worker = described_class.new

      expect(worker).to receive(:log_extra_metadata_on_done).with(:removed_stale_merge_schedules_count, 2)

      worker.perform
    end

    context 'when there are more stale schedules than the limit' do
      before do
        stub_const("#{described_class}::STALE_SCHEDULE_REMOVAL_LIMIT", 1)
      end

      it 'removes only up to the limit per run' do
        expect { perform }.to change { MergeRequests::MergeSchedule.count }.by(-1)
      end
    end

    context 'when removing one schedule raises' do
      let(:error) { ActiveRecord::StatementInvalid.new('boom') }

      before do
        allow(SystemNoteService).to receive(:remove_stale_merge_schedule).and_wrap_original do |original, mr, *args|
          raise error if mr == stale_closed_mr

          original.call(mr, *args)
        end
      end

      it 'tracks the error and still removes the others', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, merge_request_id: stale_closed_mr.id)

        expect { perform }.not_to raise_error

        expect(MergeRequests::MergeSchedule.for_merge_request(stale_closed_mr)).to exist
        expect(MergeRequests::MergeSchedule.for_merge_request(other_stale_closed_mr)).not_to exist
      end

      it 'still enqueues the scheduled merge request' do
        expect(AutoMergeProcessWorker).to receive(:bulk_perform_in).with(
          anything, [[{ 'merge_request_id' => scheduled_mr.id }]]
        )

        perform
      end
    end
  end

  context 'with scheduling delay' do
    before do
      stub_const("#{described_class}::BATCH_SIZE", 1)
    end

    let!(:other_scheduled_mr) do
      create(
        :merge_request, :skip_diff_creation, :unique_branches,
        author: user, merge_user: user, auto_merge_enabled: true
      ).tap do |mr|
        create(:merge_request_merge_schedule, merge_request: mr, merge_after: 1.minute.ago)
      end
    end

    it 'schedules AutoMergeProcessWorker for each batch with increasing delay', :aggregate_failures do
      expect(AutoMergeProcessWorker)
        .to receive(:bulk_perform_in)
        .with(1.second, [[{ 'merge_request_id' => scheduled_mr.id }]])
        .and_call_original

      expect(AutoMergeProcessWorker)
        .to receive(:bulk_perform_in)
        .with(7.seconds, [[{ 'merge_request_id' => other_scheduled_mr.id }]])
        .and_call_original

      perform
    end
  end
end
