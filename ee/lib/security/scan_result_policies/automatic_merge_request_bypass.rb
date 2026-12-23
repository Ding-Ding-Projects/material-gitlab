# frozen_string_literal: true

module Security
  module ScanResultPolicies
    class AutomaticMergeRequestBypass
      class << self
        # @param project [Project]
        # @return [Boolean]
        def enabled?(project)
          ::Feature.enabled?(:merge_request_approval_policy_auto_bypass, project) &&
            project.licensed_feature_available?(:security_orchestration_policies)
        end

        # @param user [User, nil] the merge request author
        # @return [Boolean] whether the user is a bot that can be bypassed automatically
        def eligible_author?(user)
          user.present? &&
            (user.service_account? || user.project_bot?) &&
            !user.composite_ai_service_account?
        end

        def schedule_recheck(merge_request, actor: nil, policy_configuration_id: nil)
          return unless recheck_applicable?(merge_request)

          params = { 'policy_configuration_id' => policy_configuration_id }.compact
          RecheckAutomaticBypassWorker.perform_async(merge_request.id, actor&.id, params)
        end

        # @note A push to a target branch can make an automatic bypass stale too, for example with a force-push.
        # @param project [Project] the pushed project
        # @param source_branch_merge_requests [Array<MergeRequest>]
        # @param target_branch_merge_requests [ActiveRecord::Relation<MergeRequest>] of the pushed project
        # @param actor [User] the pusher
        def schedule_push_rechecks(project, source_branch_merge_requests, target_branch_merge_requests, actor:)
          merge_requests = source_branch_merge_requests.select { |merge_request| enabled?(merge_request.project) }
          merge_requests += stale_merge_requests(project, target_branch_merge_requests) if enabled?(project)
          return if merge_requests.empty?

          ActiveRecord::Associations::Preloader.new(records: merge_requests, associations: :author).call

          merge_requests.each { |merge_request| schedule_recheck(merge_request, actor: actor) }
        end

        def recheck_applicable?(merge_request)
          enabled?(merge_request.project) && eligible_author?(merge_request.author)
        end

        private

        def stale_merge_requests(project, merge_requests)
          stale_bypass_merge_request_ids = ::Security::ApprovalPolicyMergeRequestBypassEvent
            .for_project(project).stale_automatic.select_merge_request_ids

          merge_requests.id_in(stale_bypass_merge_request_ids).to_a
        end
      end
    end
  end
end
