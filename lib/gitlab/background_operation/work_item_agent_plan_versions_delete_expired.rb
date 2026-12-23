# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    # Workplans are EE-only, so EE implements `perform`. The cursor is declared
    # here so a worker row queued before a downgrade to CE still resolves and finishes.
    class WorkItemAgentPlanVersionsDeleteExpired < BaseOperationWorker
      operation_name :destroy
      feature_category :team_planning
      cursor :id

      # Rows keep crossing the retention cutoff, so each pass starts again from the lowest id.
      reset_cursor!

      def perform; end
    end
  end
end

Gitlab::BackgroundOperation::WorkItemAgentPlanVersionsDeleteExpired.prepend_mod
