# frozen_string_literal: true

module EE
  module Gitlab
    module BackgroundOperation
      # Enforces the data retention policy for `work_item_agent_plan_versions`.
      # Batching is unscoped because no index leads with `created_at`, so each sub-batch filters.
      module WorkItemAgentPlanVersionsDeleteExpired
        extend ::Gitlab::Utils::Override

        RETENTION_PERIOD = 365.days

        # @note Each version is destroyed one by one, so its file in object storage goes with it.
        #   The current version of a plan stays, so `current_version_id` never names a deleted row.
        override :perform
        def perform
          cutoff = RETENTION_PERIOD.ago

          each_sub_batch do |sub_batch|
            # rubocop:disable CodeReuse/ActiveRecord -- Loads the expired versions of the sub-batch
            # rubocop:disable Rails/WhereRange -- Explicit operator reads clearer than a beginless range
            current = ::WorkItems::AgentPlan
              .where('work_item_agent_plans.work_item_id = work_item_agent_plan_versions.work_item_id')
              .where('work_item_agent_plans.current_version_id = work_item_agent_plan_versions.id')
            versions = ::WorkItems::AgentPlanVersion
              .where(id: sub_batch.select(:id))
              .where('created_at < ?', cutoff)
              .where(current.arel.exists.not)
            # rubocop:enable CodeReuse/ActiveRecord
            # rubocop:enable Rails/WhereRange

            versions.each(&:destroy!).size
          end
        end
      end
    end
  end
end
