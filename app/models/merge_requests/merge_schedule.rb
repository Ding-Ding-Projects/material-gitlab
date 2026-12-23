# frozen_string_literal: true

module MergeRequests
  class MergeSchedule < ApplicationRecord
    include FromUnion

    self.table_name = 'merge_request_merge_schedules'

    STALE_AFTER = 1.week

    belongs_to :merge_request, optional: false, inverse_of: :merge_schedule

    scope :for_merge_request, ->(merge_request) { where(merge_request: merge_request) }
    scope :for_closed_merge_requests, -> { joins(:merge_request).merge(MergeRequest.closed) }
    scope :preload_merge_request_and_target_project, -> { preload(merge_request: :target_project) }
    # A past merge_after doesn't block merging but a merge_before does, so only a schedule without one goes stale.
    scope :stale, -> { where(merge_before: nil, merge_after: ...STALE_AFTER.ago) }

    before_validation :set_sharding_key

    validates :merge_after, presence: true
    validate :validate_time_range

    def set_sharding_key
      self.project_id = merge_request&.target_project&.id
    end

    def validate_time_range
      return unless merge_after.present? && merge_before.present?
      return if merge_after < merge_before

      errors.add(:merge_before, _('must be after the start time'))
    end
  end
end
