# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::MergeSchedule, feature_category: :code_review_workflow do
  subject { build(:merge_request_merge_schedule) }

  describe 'associations' do
    it { is_expected.to belong_to(:merge_request).required }
  end

  describe '.for_merge_request' do
    it 'returns the schedule of the merge request' do
      schedule = create(:merge_request_merge_schedule)
      create(:merge_request_merge_schedule)

      expect(described_class.for_merge_request(schedule.merge_request)).to contain_exactly(schedule)
    end
  end

  describe '.for_closed_merge_requests' do
    let_it_be(:closed_mr) { create(:merge_request, :closed) }
    let_it_be(:closed_schedule) { create(:merge_request_merge_schedule, merge_request: closed_mr) }

    before_all do
      create(:merge_request_merge_schedule)
      create(:merge_request_merge_schedule, merge_request: create(:merge_request, :merged))
    end

    it 'returns only schedules of closed merge requests' do
      expect(described_class.for_closed_merge_requests).to contain_exactly(closed_schedule)
    end
  end

  describe '.preload_merge_request_and_target_project' do
    let_it_be(:schedule) { create(:merge_request_merge_schedule) }

    it 'loads the merge request and its target project', :aggregate_failures do
      loaded = described_class.preload_merge_request_and_target_project.find(schedule.id)

      expect(loaded.association(:merge_request)).to be_loaded
      expect(loaded.merge_request.association(:target_project)).to be_loaded
    end
  end

  describe '.stale', :freeze_time do
    def create_schedule(merge_after:, merge_before: nil)
      create(:merge_request_merge_schedule, merge_after: merge_after, merge_before: merge_before)
    end

    let!(:stale_schedule) { create_schedule(merge_after: 1.week.ago - 1.second) }

    before do
      create_schedule(merge_after: 1.week.ago)
      create_schedule(merge_after: 1.day.ago)
      create_schedule(merge_after: 8.days.ago, merge_before: 1.day.from_now)
      create_schedule(merge_after: 8.days.ago, merge_before: 1.day.ago)
    end

    it 'returns only schedules without an end time that started more than a week ago' do
      expect(described_class.stale).to contain_exactly(stale_schedule)
    end
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:merge_after) }

    describe '#validate_time_range' do
      let(:now) { Time.current }

      it 'is valid when only merge_after is set' do
        schedule = build(:merge_request_merge_schedule, merge_after: now + 1.hour, merge_before: nil)
        expect(schedule).to be_valid
      end

      it 'is valid when merge_after is before merge_before' do
        schedule = build(:merge_request_merge_schedule, merge_after: now + 1.hour, merge_before: now + 2.hours)
        expect(schedule).to be_valid
      end

      it 'is invalid when merge_after is after merge_before' do
        schedule = build(:merge_request_merge_schedule, merge_after: now + 2.hours, merge_before: now + 1.hour)
        expect(schedule).to be_invalid
        expect(schedule.errors[:merge_before]).to include(_('must be after the start time'))
      end

      it 'is invalid when merge_after equals merge_before' do
        schedule = build(:merge_request_merge_schedule, merge_after: now + 1.hour, merge_before: now + 1.hour)
        expect(schedule).to be_invalid
        expect(schedule.errors[:merge_before]).to include(_('must be after the start time'))
      end
    end
  end

  describe 'callbacks' do
    let(:merge_request) { create(:merge_request, :skip_diff_creation) }
    let(:schedule) do
      create(:merge_request_merge_schedule, merge_request: merge_request,
        project_id: merge_request.target_project.id + 1)
    end

    it 'overrides project_id to the correct sharding key' do
      expect(schedule.project_id).to eq(merge_request.target_project.id)
    end
  end
end
