# frozen_string_literal: true

module MergeTrains
  # Cancels a merge train pipeline outside the merge train refresh, which
  # keeps the refresh fast and lets a failed cancellation be retried.
  class CancelPipelineWorker
    include ApplicationWorker

    data_consistency :sticky

    queue_namespace :auto_merge
    feature_category :merge_trains
    urgency :low
    defer_on_database_health_signal :gitlab_ci, [:p_ci_pipelines, :p_ci_builds], 1.minute

    deduplicate :until_executed
    idempotent!

    loggable_arguments 0, 1

    # @note The replacement or removal has committed. A queue outage must not abort the car or skip ref cleanup.
    def self.enqueue(pipeline_id, auto_canceled_by_pipeline_id = nil)
      perform_async(pipeline_id, auto_canceled_by_pipeline_id)
    rescue StandardError => e
      Gitlab::ErrorTracking.track_exception(e, pipeline_id: pipeline_id,
        auto_canceled_by_pipeline_id: auto_canceled_by_pipeline_id)
    end

    def perform(pipeline_id, auto_canceled_by_pipeline_id = nil)
      pipeline = ::Ci::Pipeline.find_by_id(pipeline_id)
      return unless pipeline

      auto_canceled_by = ::Ci::Pipeline.find_by_id(auto_canceled_by_pipeline_id) if auto_canceled_by_pipeline_id

      ::Ci::CancelPipelineService.new(
        pipeline: pipeline,
        current_user: nil,
        auto_canceled_by_pipeline: auto_canceled_by,
        execute_async: false,
        cascade_from_finished_pipeline: true
      ).force_execute
    end
  end
end
