# frozen_string_literal: true

module MergeRequests
  # Removes the stale merge schedule of a closed merge request, records it in a system note by the
  # automation bot, and logs the removed start time so it can be restored. A reopened merge request
  # merges the same, because a stale schedule no longer blocks merging.
  class RemoveStaleMergeScheduleService
    def initialize(merge_schedule)
      @merge_schedule = merge_schedule
      @merge_request = merge_schedule.merge_request
    end

    def execute
      return not_removed unless merge_request.closed?

      # Creating the bot takes an exclusive lease, which can't happen inside the transaction.
      bot = Users::Internal.in_organization(merge_request.project.organization_id).automation_bot

      response = MergeRequest.transaction { remove_with_note(bot) } || note_not_saved
      log_removal if response.success?
      response
    end

    private

    attr_reader :merge_schedule, :merge_request

    def remove_with_note(bot)
      # Re-checks the schedule, which may have changed since the caller loaded it.
      return not_removed if MergeSchedule.for_merge_request(merge_request).stale.delete_all == 0

      note = SystemNoteService.remove_stale_merge_schedule(merge_request, merge_request.project, bot)
      raise ActiveRecord::Rollback unless note.persisted?

      ServiceResponse.success
    end

    def log_removal
      Gitlab::AppJsonLogger.info(
        message: 'Removed stale merge schedule',
        Labkit::Fields::CLASS_NAME => self.class.name,
        merge_request_id: merge_request.id,
        Labkit::Fields::GL_PROJECT_ID => merge_request.target_project_id,
        merge_after: merge_schedule.merge_after
      )
    end

    def not_removed
      ServiceResponse.error(message: 'No stale merge schedule to remove', reason: :not_stale)
    end

    def note_not_saved
      ServiceResponse.error(message: 'Could not save the system note', reason: :note_not_saved)
    end
  end
end
