# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "User creates dependency firewall policy", :js, feature_category: :security_policy_management do
  let_it_be(:owner) { create(:user, :with_namespace) }
  let_it_be(:group) { create(:group, owners: owner) }
  let_it_be_with_reload(:project) { create(:project, :repository, namespace: group) }
  let_it_be(:path_to_policy_editor) { new_project_security_policy_path(project) }
  let_it_be(:policy_management_project) { create(:project, :repository, namespace: group) }
  let_it_be(:policy_configuration) do
    create(
      :security_orchestration_policy_configuration,
      security_policy_management_project: policy_management_project,
      project: project
    )
  end

  before do
    sign_in(owner)
    stub_licensed_features(security_orchestration_policies: true, dependency_firewall: true)
    stub_feature_flags(dependency_firewall_access: group, dependency_firewall_fallback_behavior: group)
    visit(path_to_policy_editor)
    within_testid("dependency_firewall_policy-card") do
      click_link _('Select policy')
    end
    find_by_testid('policy-name-text')
  end

  it "keeps the fallback behavior choice through the YAML view and saves it" do
    fill_in _('Name'), with: 'Block malicious packages'
    check _('Malicious packages'), allow_label_click: true
    within_testid('fallback-behavior-version-unknown') { click_button _('Warn') }

    click_button _('.yaml mode')
    expect(page).to have_css('.gl-source-editor .view-lines', text: 'version_unknown: warn')

    click_button _('Rule mode')
    within_testid('fallback-behavior-version-unknown') do
      expect(page).to have_button(_('Warn'), class: 'selected')
    end

    click_button _('Configure with a merge request')
    expect(page).to have_current_path(project_merge_request_path(policy_management_project, 1))

    merge_request = policy_management_project.merge_requests.last
    policy_yaml = policy_management_project.repository
      .blob_at(merge_request.source_branch, Security::OrchestrationPolicyConfiguration::POLICY_PATH).data

    expect(YAML.safe_load(policy_yaml).dig('dependency_firewall_policy', 0, 'fallback_behavior'))
      .to eq('version_unknown' => 'warn')
  end
end
