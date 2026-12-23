# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "projects/security/policies/index", feature_category: :security_policy_management do
  let(:user) { project.first_owner }
  let(:project) { create(:project) }
  let(:configuration) { nil }

  before do
    configuration
    sign_in(user)
    render template: 'projects/security/policies/index', locals: { project: project }
  end

  it 'renders the security policies list root' do
    expect(rendered).to have_css('#js-security-policies-list')
  end

  it 'passes the namespace path as a data attribute' do
    expect(rendered).to have_css(
      "#js-security-policies-list[data-namespace-path='#{project.full_path}']"
    )
  end

  # The list reads these permissions from `Namespace.userPermissions` instead.
  it 'does not pass the permission data attributes', :aggregate_failures do
    expect(rendered).to have_no_css('#js-security-policies-list[data-disable-scan-policy-update]')
    expect(rendered).to have_no_css('#js-security-policies-list[data-disable-security-policy-project]')
  end

  it 'passes the policy.yml state as flat flags', :aggregate_failures do
    expect(rendered).to have_css("#js-security-policies-list[data-policy-project-linked='false']")
    expect(rendered).to have_css("#js-security-policies-list[data-policy-yaml-missing='false']")
    expect(rendered).to have_css("#js-security-policies-list[data-policy-yaml-has-syntax-errors='false']")
  end

  it 'does not pass the assigned policy project' do
    expect(rendered).to have_no_css('#js-security-policies-list[data-assigned-policy-project]')
  end

  context 'when the project has a security policy project without a policy.yml' do
    let(:configuration) do
      create(:security_orchestration_policy_configuration, project: project)
    end

    it 'flags the policy.yml as missing', :aggregate_failures do
      expect(rendered).to have_css("#js-security-policies-list[data-policy-project-linked='true']")
      expect(rendered).to have_css("#js-security-policies-list[data-policy-yaml-missing='true']")
      expect(rendered).to have_css("#js-security-policies-list[data-policy-yaml-has-syntax-errors='false']")
    end
  end
end
