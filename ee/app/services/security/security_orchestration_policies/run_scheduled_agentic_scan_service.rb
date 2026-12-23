# frozen_string_literal: true

module Security
  module SecurityOrchestrationPolicies
    # Starts the Duo flow for scheduled agentic scans as the policy trigger's autonomous account.
    class RunScheduledAgenticScanService < ::BaseProjectService
      include ::Gitlab::Loggable
      include ::Gitlab::Utils::StrongMemoize
      include ::Security::SecurityOrchestrationPolicies::CadenceChecker

      # Must be the flow enabled for the project, or the consumer lookup matches nothing and every scan skips.
      SCAN_TYPE_TO_FLOW_REFERENCE = {
        "business_logic" => ::Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE
      }.freeze

      # Each schedule tick runs agentic scans on at most this many of the rule's branches.
      BRANCH_LIMIT = 5

      def execute
        agentic_actions = Array(params[:actions]).uniq { |action| action[:scan].to_s }
        return ServiceResponse.success(payload: { triggered: [] }) if agentic_actions.empty?

        unless ::Security::ScanExecutionPolicy.agentic_scan_available?(project)
          log_skip('Agentic scan analyzer is not available for project', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        unless ::Feature.enabled?(:autonomous_service_account_execution, project)
          log_skip('Autonomous service account execution is disabled for project', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        # Policies saved before validation enforced a daily cadence, or pushed straight to the policy project.
        unless at_most_daily_cadence?(rule_schedule.cron.to_s)
          log_skip('Schedule runs more than once a day', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        unless rule
          log_skip('Schedule rule no longer exists in the policy', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        # More rules would multiply the daily runs and the branch limit.
        if Array.wrap(rule_schedule.policy[:rules]).size > 1
          log_skip('Policy has more than one schedule rule', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        unless rule_branches.include?(params[:branch])
          log_skip('Branch no longer matches the rule', agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        unless within_branch_limit?
          log_skip("Branch is beyond the first #{BRANCH_LIMIT} branches of the rule", agentic_actions.first)
          return ServiceResponse.success(payload: { triggered: [] })
        end

        triggered = agentic_actions.filter_map { |action| run_action(action) }

        ServiceResponse.success(payload: { triggered: triggered })
      end

      private

      def run_action(action)
        flow_reference = SCAN_TYPE_TO_FLOW_REFERENCE[action[:scan].to_s]

        # System lookup: no user acts on a scheduled scan, and RunService authorizes the
        # trigger's dedicated account against the consumer it returns.
        consumer = ::Ai::Catalog::ItemConsumer.find_by_project_and_flow_reference(project, flow_reference)
        return log_skip('No foundational-flow consumer provisioned for agentic scan', action) unless consumer

        provisioned = ::Ai::FlowTriggers::ProvisionSystemTriggerService.new(
          project: project,
          params: {
            item_consumer: consumer,
            event_type: :security_policy,
            audit_message: trigger_audit_message(action)
          }
        ).execute

        if provisioned.error?
          return log_skip(provisioned.message, action,
            Labkit::Fields::ERROR_MESSAGE => provisioned.payload[:error_message])
        end

        trigger = provisioned.payload[:trigger]
        result = ::Ai::FlowTriggers::RunService.new(
          project: project,
          flow_trigger: trigger,
          trigger_source: :system,
          source_branch: params[:branch]
        ).execute({ event: :security_policy, input: scheduled_prompt(action) })

        unless result.success?
          return log_skip('Scheduled agentic scan failed to start', action,
            Labkit::Fields::ERROR_MESSAGE => result.message, Labkit::Fields::ERROR_TYPE => result.reason)
        end

        flow_reference
      end

      def trigger_audit_message(action)
        "Flow trigger created for scheduled #{action[:scan]} scans of policy '#{params[:policy_name]}'"
      end

      def rule_schedule
        params[:rule_schedule]
      end

      def rule
        rule_schedule.policy&.dig(:rules, rule_schedule.rule_index)
      end
      strong_memoize_attr :rule

      # @note Protected branch patterns such as `release/*` can match themselves, so it keeps only real branches.
      def rule_branches
        ::Security::SecurityOrchestrationPolicies::PolicyBranchesService
          .new(project: project)
          .scan_execution_branches([rule], track_event: false) & project.repository.branch_names
      end
      strong_memoize_attr :rule_branches

      # @note Sorts the default branch first, then by name, so every tick picks the same branches.
      def within_branch_limit?
        rule_branches
          .sort_by { |name| [name == project.default_branch ? 0 : 1, name] }
          .first(BRANCH_LIMIT)
          .include?(params[:branch])
      end

      def scheduled_prompt(action)
        {
          source: "scan_execution_policy",
          scan: action[:scan],
          branch: params[:branch],
          policy_name: params[:policy_name]
        }.to_json
      end

      def log_skip(message, action, **extra)
        ::Gitlab::AppJsonLogger.warn(
          build_structured_payload_labkit(
            Labkit::Fields::LOG_MESSAGE => "#{message}; skipping",
            Labkit::Fields::GL_PROJECT_ID => project.id,
            scan: action[:scan],
            foundational_flow_reference: SCAN_TYPE_TO_FLOW_REFERENCE[action[:scan].to_s],
            policy_name: params[:policy_name],
            **extra
          )
        )

        nil
      end
    end
  end
end
