# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Governance::SessionWorkflowLinkType, feature_category: :compliance_management do
  include_context 'with AI governance session links for a compliance user'

  let_it_be(:parent_workflow) { create(:duo_workflows_workflow, project: project) }
  let_it_be(:private_parent_workflow) { create(:duo_workflows_workflow, project: private_project) }
  let_it_be(:readable_link) do
    create(:duo_workflows_workflow_workflow, workflow: workflow, linked_workflow: parent_workflow)
  end

  let_it_be(:unreadable_link) do
    create(:duo_workflows_workflow_workflow, workflow: workflow, linked_workflow: private_parent_workflow)
  end

  let(:artifact_field) { 'linkedSession' }
  let(:link_type_enum) { 'DuoWorkflowWorkflowLinkType' }
  let(:readable_artifact_gid) { parent_workflow.to_global_id.to_s }

  specify { expect(described_class.graphql_name).to eq('AiGovernanceSessionWorkflowLink') }

  it_behaves_like 'an AI governance session link type'

  describe 'resolving the linked session' do
    include GraphqlHelpers
    include Graphql::ResolverFactories

    let(:user) { compliance_user }
    let(:link_type) { described_class }
    let(:query_string) { '{ link { id linkedSession { id flowType webPath } } }' }
    let(:query_type) do
      resolver = new_resolver(link)
      type = link_type
      query_factory { |query| query.field :link, type, null: true, resolver: resolver }
    end

    subject(:linked_session) { execute_query(query_type).to_h.dig('data', 'link', 'linkedSession') }

    before do
      stub_licensed_features(
        custom_roles: true, project_level_compliance_dashboard: true, group_level_compliance_dashboard: true
      )
    end

    context 'when the parent is readable' do
      let(:link) { readable_link }

      it 'returns its identifiers only', :aggregate_failures do
        expect(linked_session).to eq(
          'id' => parent_workflow.to_global_id.to_s,
          'flowType' => 'software_development',
          'webPath' => Gitlab::Routing.url_helpers.project_automate_agent_session_path(project, parent_workflow.id)
        )
      end
    end

    context 'when the parent is not readable' do
      let(:link) { unreadable_link }

      it { is_expected.to be_nil }
    end

    context 'when the parent is a private messaging session the user did not invoke' do
      let_it_be(:private_messaging_parent) do
        create(:duo_workflows_workflow, project: project,
          messaging_callback_context: { 'adapter' => 'slack', 'team_id' => 'T1', 'channel_id' => 'C1' })
      end

      let_it_be(:private_messaging_link) do
        create(:duo_workflows_workflow_workflow, workflow: workflow, linked_workflow: private_messaging_parent)
      end

      let(:link) { private_messaging_link }

      it 'hides the parent', :aggregate_failures do
        expect(Ability.allowed?(compliance_user, :read_agent_artifacts, private_messaging_parent)).to be(false)
        expect(linked_session).to be_nil
      end
    end

    context 'when the parent has no project' do
      let_it_be(:namespace_parent) { create(:duo_workflows_workflow, project: nil, namespace: group) }
      let_it_be(:namespace_link) do
        create(:duo_workflows_workflow_workflow, workflow: workflow, linked_workflow: namespace_parent,
          project: nil, namespace: group)
      end

      let(:link) { namespace_link }

      it 'returns a nil web path', :aggregate_failures do
        expect(linked_session).to include('id' => namespace_parent.to_global_id.to_s, 'webPath' => nil)
      end
    end
  end
end
