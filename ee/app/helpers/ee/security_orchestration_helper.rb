# frozen_string_literal: true

module EE
  module SecurityOrchestrationHelper
    GROUP_DELETION_CONFIGURATIONS_LIMIT = 10

    def can_update_security_orchestration_policy_project?(container)
      can?(current_user, :update_security_orchestration_policy_project, container) && !container.designated_as_csp?
    end

    def can_create_or_modify_security_policy?(container)
      if container.security_orchestration_policy_configuration.present?
        can?(current_user, :modify_security_policy, container)
      else
        can?(current_user, :create_security_policy, container)
      end
    end

    # @note GraphQL has no field for the policy.yml state, so the list view renders it.
    def policy_yaml_state_data(container)
      configuration = container&.security_orchestration_policy_configuration
      unless configuration
        return { policy_project_linked: 'false', policy_yaml_missing: 'false', policy_yaml_has_syntax_errors: 'false' }
      end

      policy_yaml_missing = configuration.policy_yaml_missing?

      {
        # Lets the list say "linked" when the user cannot read the policy project through GraphQL.
        policy_project_linked: 'true',
        policy_yaml_missing: policy_yaml_missing.to_s,
        policy_yaml_has_syntax_errors: (!policy_yaml_missing && !configuration.policy_configuration_valid?).to_s
      }
    end

    def enabled_policy_experiments(container)
      return [] unless container&.security_orchestration_policy_configuration

      container
        .security_orchestration_policy_configuration
        .enabled_experiments
    end

    def orchestration_policy_data(container, policy_type = nil, policy = nil, cancel_path: nil)
      return unless container

      {
        namespace_id: container.id,
        namespace_path: container.full_path,
        policies_path: cancel_path || security_policies_path(container),
        policy: policy&.to_json,
        policy_editor_empty_state_svg_path: image_path('illustrations/monitoring/unable_to_connect.svg'),
        policy_project_linked: container.security_orchestration_policy_configuration.present?.to_s,
        policy_type: policy_type,
        role_approver_types: ::Security::ScanResultPolicy::ALLOWED_ROLES,
        scan_policy_documentation_path: help_page_path('user/application_security/policies/_index.md'),
        software_licenses: software_licenses,
        global_group_approvers_enabled:
          ::Gitlab::CurrentSettings.security_policy_global_group_approvers_enabled.to_json,
        timezones: timezone_data(format: :full).to_json,
        max_active_scan_execution_policies_reached: max_active_scan_execution_policies_reached?(container).to_s,
        max_active_scan_result_policies_reached: max_active_scan_result_policies_reached?(container).to_s,
        max_scan_result_policies_allowed: scan_result_policies_limit,
        max_scan_execution_policies_allowed: scan_execution_policies_per_configuration_limit(container),
        max_active_pipeline_execution_policies_reached: max_active_pipeline_execution_policies_reached?(container).to_s,
        max_pipeline_execution_policies_allowed: pipeline_execution_policies_per_configuration_limit(container),
        max_active_vulnerability_management_policies_reached:
          max_active_vulnerability_management_policies_reached?(container).to_s,
        max_vulnerability_management_policies_allowed: vulnerability_management_policies_limit(container),
        max_scan_execution_policy_actions: max_scan_execution_policy_actions,
        max_scan_execution_policy_schedules: max_scan_execution_policy_schedules,
        enabled_experiments: enabled_policy_experiments(container),
        access_tokens: access_tokens_for_container(container).to_json,
        policy_editor_enabled: policy_editor_enabled?.to_s
      }
    end

    def policy_editor_enabled?
      return false unless current_user&.user_preference

      current_user.user_preference.policy_advanced_editor
    end

    def security_policies_path(container)
      container.is_a?(::Project) ? project_security_policies_path(container) : group_security_policies_path(container)
    end

    def pipeline_execution_policies_per_configuration_limit(container)
      limit_service(container).pipeline_execution_policies_per_configuration_limit
    end

    def scan_execution_policies_per_configuration_limit(container)
      limit_service(container).scan_execution_policies_per_configuration_limit
    end

    def vulnerability_management_policies_limit(container)
      limit_service(container).vulnerability_management_policies_per_configuration_limit
    end

    def max_active_scan_execution_policies_reached?(container)
      active_scan_execution_policy_count(container) >= scan_execution_policies_per_configuration_limit(container)
    end

    def max_active_pipeline_execution_policies_reached?(container)
      active_pipeline_execution_policy_count(container) >=
        pipeline_execution_policies_per_configuration_limit(container)
    end

    def active_pipeline_execution_policy_count(container)
      container
        &.security_orchestration_policy_configuration
        &.active_pipeline_execution_policies
        &.length || 0
    end

    def active_scan_execution_policy_count(container)
      container
        &.security_orchestration_policy_configuration
        &.active_scan_execution_policies
        &.length || 0
    end

    def max_active_vulnerability_management_policies_reached?(container)
      limit = vulnerability_management_policies_limit(container)
      active_vulnerability_management_policy_count(container) >= limit
    end

    def active_vulnerability_management_policy_count(container)
      container
        &.security_orchestration_policy_configuration
        &.active_vulnerability_management_policies
        &.length || 0
    end

    def max_active_scan_result_policies_reached?(container)
      active_scan_result_policy_count(container) >= scan_result_policies_limit
    end

    def scan_result_policies_limit
      ::Gitlab::CurrentSettings.security_approval_policies_limit
    end

    def active_scan_result_policy_count(container)
      container
        &.security_orchestration_policy_configuration
        &.active_scan_result_policies
        &.length || 0
    end

    def max_scan_execution_policy_actions
      ::Gitlab::CurrentSettings.scan_execution_policies_action_limit
    end

    def max_scan_execution_policy_schedules
      ::Gitlab::CurrentSettings.scan_execution_policies_schedule_limit
    end

    def breadcrumb_by_type(policy_type)
      policy_types_map = {
        "approval_policy" => s_("SecurityOrchestration|New merge request approval policy"),
        "scan_result_policy" => s_("SecurityOrchestration|New merge request approval policy"),
        "scan_execution_policy" => s_("SecurityOrchestration|New scan execution policy"),
        "pipeline_execution_policy" => s_("SecurityOrchestration|New pipeline execution policy"),
        "vulnerability_management_policy" => s_("SecurityOrchestration|New vulnerability management policy"),
        "dependency_firewall_policy" => s_("SecurityOrchestration|New dependency firewall policy")
      }

      policy_types_map.fetch(policy_type.to_s, s_("SecurityOrchestration|New policy"))
    end

    def security_configurations_preventing_project_deletion(project)
      unless ::Security::PolicyAvailability.any_available?(project)
        return ::Security::OrchestrationPolicyConfiguration.none
      end

      ::Security::OrchestrationPolicyConfiguration.for_management_project(project)
    end

    def policy_configurations_within_group(group)
      unless ::Security::PolicyAvailability.available?(group, :security_orchestration_policies)
        return ::Security::OrchestrationPolicyConfiguration.none
      end

      ::Security::OrchestrationPolicyConfiguration.for_management_project(group.all_project_ids)
    end

    def security_configurations_preventing_group_deletion(group)
      configurations = policy_configurations_within_group(group)

      {
        limited_configurations: configurations.limit(GROUP_DELETION_CONFIGURATIONS_LIMIT),
        has_more: configurations.has_more_than_limit?(GROUP_DELETION_CONFIGURATIONS_LIMIT)
      }
    end

    def access_tokens_for_container(container)
      params = { impersonation: false, state: 'active', sort: 'created_at_desc' }

      if container.is_a?(::Project)
        params[:users] = container.bots
      else
        # Without group and user_types, groups with tens of thousands of bots time out. Pass both: together they
        # match the (group_id, user_type, expires_at) index prefix. group_id goes stale on transfer:
        # https://gitlab.com/gitlab-org/gitlab/-/work_items/640033
        params.merge!(
          users: ::User.by_bot_namespace_ids(container.self_and_ancestor_ids),
          group: container.root_ancestor,
          user_types: [:project_bot]
        )
      end

      return [] if params[:users].empty?

      ::PersonalAccessTokensFinder
        .new(params)
        .execute
        .select(:id, :name)
        .map { |t| { id: t.id, name: t.name } }
    end

    private

    def software_licenses
      ::Gitlab::SPDX::Catalogue.latest_active_license_names
    end

    def limit_service(container)
      ::Security::SecurityOrchestrationPolicies::LimitService.new(container: container)
    end
  end
end
