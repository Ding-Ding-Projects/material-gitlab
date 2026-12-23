# frozen_string_literal: true

# rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- latency-sensitive, tiny DB load, as Todos::BadgeSyncWorker
module Todos
  # Tells one user's mobile app widgets to reload after their to-dos changed
  # (TodoService#enqueue_widget_reload). Delivery lives in
  # Notifications::MobilePush::SendWidgetReloadService; this worker paces it.
  #
  # One job per user, delayed by DELAY and deduplicated including the
  # scheduled set, so a burst of changes is one push. At most one push per
  # user per MIN_INTERVAL: WidgetKit budgets reloads, and a widget that
  # spends its budget stops updating. A job that comes too early sends
  # nothing and schedules one for the end of the interval instead, so the
  # last change of a burst still reaches the widget.
  class WidgetReloadWorker
    include ApplicationWorker

    DELAY = 5.seconds
    MIN_INTERVAL = 1.minute

    data_consistency :delayed
    feature_category :mobile
    urgency :low
    worker_has_external_dependencies!
    idempotent!
    # `until_executing`: the lock goes when the job starts, so the job can
    # schedule its own follow-up and a change that lands while it runs is
    # not lost.
    deduplicate :until_executing, including_scheduled: true

    def perform(user_id)
      lease = Gitlab::ExclusiveLease.new(lease_key(user_id), timeout: MIN_INTERVAL.to_i)

      unless lease.try_obtain
        # Redis rounds the TTL to whole seconds and `ttl` is nil once the key is
        # gone: retry a second later, not a whole interval later.
        self.class.perform_in(lease.ttl.to_i + 1, user_id)
        log_extra_metadata_on_done(:result, 'deferred')
        return
      end

      response = ::Notifications::MobilePush::SendWidgetReloadService.new(user_id).execute

      response.payload.each do |key, value|
        log_extra_metadata_on_done(key, value)
      end
    end

    private

    def lease_key(user_id)
      "todos:widget_reload_worker:#{user_id}"
    end
  end
end
# rubocop:enable Sidekiq/EnforceDatabaseHealthSignalDeferral
