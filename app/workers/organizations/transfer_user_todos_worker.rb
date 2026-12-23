# frozen_string_literal: true

module Organizations
  class TransferUserTodosWorker
    include ApplicationWorker
    include Sidekiq::InterruptionsExhausted

    data_consistency :sticky
    idempotent!

    feature_category :organization
    urgency :low
    loggable_arguments 1, 2, 3
    sidekiq_options max_retries_after_interruption: 10
    concurrency_limit -> { 10 }

    defer_on_database_health_signal :gitlab_main_org, [:todos], 1.minute

    MAX_RUNTIME = 3.minutes
    REQUEUE_DELAY = 2.minutes

    # The users are already in the new organization, so a transfer re-run skips them: log the
    # arguments so the job can be re-run by hand.
    sidekiq_retries_exhausted do |job, exception|
      log_transfer_failure(job, 'User todo transfer failed: retries exhausted', exception: exception)
    end

    sidekiq_interruptions_exhausted do |job|
      log_transfer_failure(job, 'User todo transfer failed: interruptions exhausted')
    end

    def perform(user_ids, old_organization_id, new_organization_id, cursor = nil)
      old_organization = Organization.find_by_id(old_organization_id)
      new_organization = Organization.find_by_id(new_organization_id)

      unless old_organization && new_organization
        logger.error(
          structured_payload(
            message: 'User todo transfer failed: organization not found',
            old_organization_id: old_organization_id,
            new_organization_id: new_organization_id,
            Labkit::Fields::GL_ORGANIZATION_ID => new_organization_id,
            user_ids: user_ids
          )
        )

        return
      end

      started_at = Gitlab::Metrics::System.monotonic_time
      result = Transfer::UserTodosService.new(
        user_ids: user_ids,
        old_organization: old_organization,
        new_organization: new_organization,
        cursor: cursor,
        runtime_limiter: Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
      ).execute

      next_cursor = result.payload[:cursor]
      if next_cursor
        self.class.perform_in(REQUEUE_DELAY, user_ids, old_organization_id, new_organization_id, next_cursor)
        log_extra_metadata_on_done(:requeued_with_cursor, next_cursor)
      end

      log_extra_metadata_on_done(:todos_count, result.payload[:todos_count])
      log_extra_metadata_on_done(:authors_remapped_count, result.payload[:authors_remapped_count])
      log_extra_metadata_on_done(:duration_s, (Gitlab::Metrics::System.monotonic_time - started_at).round(6))
    end

    def self.log_transfer_failure(job, message, exception: nil)
      user_ids, old_organization_id, new_organization_id, cursor = job['args']

      payload = {
        Labkit::Fields::CLASS_NAME => name,
        Labkit::Fields::LOG_MESSAGE => message,
        Labkit::Fields::GL_ORGANIZATION_ID => new_organization_id,
        user_ids: user_ids,
        old_organization_id: old_organization_id,
        new_organization_id: new_organization_id,
        cursor: cursor
      }

      if exception
        payload[Labkit::Fields::ERROR_TYPE] = exception.class.name
        payload[Labkit::Fields::ERROR_MESSAGE] = exception.message
      end

      Gitlab::AppJsonLogger.error(payload)
    end
    private_class_method :log_transfer_failure
  end
end
