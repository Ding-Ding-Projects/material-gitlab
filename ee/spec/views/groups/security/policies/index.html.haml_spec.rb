# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "groups/security/policies/index", feature_category: :security_policy_management do
  let_it_be(:user) { build_stubbed(:user) }
  let_it_be(:group) { build_stubbed(:group, namespace_settings: build_stubbed(:namespace_settings)) }

  let(:configuration) { nil }

  before do
    allow(view).to receive(:current_user).and_return(user)
    # An unsaved group has no policy configuration.
    allow(group).to receive(:security_orchestration_policy_configuration).and_return(configuration)

    render template: 'groups/security/policies/index', locals: { group: group }
  end

  it 'renders the security policies list root' do
    expect(rendered).to have_css('#js-group-security-policies-list')
  end

  it 'passes the namespace path' do
    expect(rendered).to have_css(
      "#js-group-security-policies-list[data-namespace-path='#{group.full_path}']"
    )
  end

  # The list reads these permissions from `Namespace.userPermissions` instead.
  it 'does not pass the permission data attributes', :aggregate_failures do
    expect(rendered).to have_no_css('#js-group-security-policies-list[data-disable-scan-policy-update]')
    expect(rendered).to have_no_css('#js-group-security-policies-list[data-disable-security-policy-project]')
  end

  it 'passes the policy.yml state as flat flags', :aggregate_failures do
    expect(rendered).to have_css("#js-group-security-policies-list[data-policy-project-linked='false']")
    expect(rendered).to have_css("#js-group-security-policies-list[data-policy-yaml-missing='false']")
    expect(rendered).to have_css("#js-group-security-policies-list[data-policy-yaml-has-syntax-errors='false']")
  end

  it 'does not pass the data the app reads from GraphQL or derives', :aggregate_failures do
    expect(rendered).to have_no_css('#js-group-security-policies-list[data-assigned-policy-project]')
    expect(rendered).to have_no_css('#js-group-security-policies-list[data-designated-as-csp]')
    expect(rendered).to have_no_css('#js-group-security-policies-list[data-root-namespace-path]')
  end

  context 'when the group has a security policy project' do
    let(:configuration) do
      instance_double(::Security::OrchestrationPolicyConfiguration,
        policy_yaml_missing?: false, policy_configuration_valid?: true)
    end

    it 'flags the policy project as linked' do
      expect(rendered).to have_css("#js-group-security-policies-list[data-policy-project-linked='true']")
    end
  end
end
