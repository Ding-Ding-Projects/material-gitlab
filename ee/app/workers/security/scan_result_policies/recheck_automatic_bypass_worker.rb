# frozen_string_literal: true

module Security
  module ScanResultPolicies
    class RecheckAutomaticBypassWorker
      include ApplicationWorker

      idempotent!
      deduplicate :until_executed, if_deduplicated: :reschedule_once
      data_consistency :sticky
      urgency :low
      defer_on_database_health_signal :gitlab_main_org, [:approval_policy_merge_request_bypass_events], 1.minute

      feature_category :security_policy_management

      def perform(merge_request_id, actor_id = nil, params = {})
        merge_request = MergeRequest.find_by_id(merge_request_id)
        return unless merge_request

        RecheckAutomaticBypassService.new(
          merge_request: merge_request,
          actor: actor_id && User.find_by_id(actor_id),
          policy_configuration_id: params['policy_configuration_id']
        ).execute
      end
    end
  end
end
