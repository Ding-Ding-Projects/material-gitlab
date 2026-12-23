# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Governance::SessionLinkedSessionType, feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project) }
  let_it_be(:user) { create(:user) }
  let_it_be(:member_role) { create(:member_role, :guest, :read_agent_artifacts, namespace: group) }
  let_it_be(:membership) { create(:group_member, :guest, member_role: member_role, user: user, group: group) }

  specify { expect(described_class.graphql_name).to eq('AiGovernanceLinkedSession') }

  it 'exposes identifiers only' do
    expect(described_class).to have_graphql_fields(:id, :flow_type, :web_path)
  end

  it 'types the id as a workflow global ID' do
    expect(described_class.fields['id'].type.to_type_signature).to eq('AiDuoWorkflowsWorkflowID!')
  end

  it { expect(described_class).to require_graphql_authorizations(:read_agent_artifacts) }

  it 'skips granular token authorization because the parent authorizes' do
    directive = described_class.directives.find { |d| d.is_a?(Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
  end

  describe 'field resolution' do
    before do
      stub_licensed_features(
        custom_roles: true, project_level_compliance_dashboard: true, group_level_compliance_dashboard: true
      )
    end

    it 'resolves the flow type from the workflow definition' do
      expect(resolve_field(:flow_type, workflow, current_user: user)).to eq('software_development')
    end

    it 'resolves the path of the session page' do
      expect(resolve_field(:web_path, workflow, current_user: user))
        .to eq(Gitlab::Routing.url_helpers.project_automate_agent_session_path(project, workflow.id))
    end

    it 'resolves a nil path when the session has no project' do
      namespace_workflow = create(:duo_workflows_workflow, project: nil, namespace: group)

      expect(resolve_field(:web_path, namespace_workflow, current_user: user)).to be_nil
    end
  end
end
