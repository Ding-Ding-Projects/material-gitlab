# frozen_string_literal: true

module Ci
  module PipelineArtifacts
    class CreateQualityReportWorker
      include ApplicationWorker

      data_consistency :always

      sidekiq_options retry: 3

      queue_namespace :pipeline_background
      feature_category :code_quality

      idempotent!

      # @note No-op kept so already-enqueued jobs drain before the class is removed.
      # @todo Remove the worker class: https://gitlab.com/gitlab-org/gitlab/-/issues/440633
      def perform(pipeline_id); end
    end
  end
end
