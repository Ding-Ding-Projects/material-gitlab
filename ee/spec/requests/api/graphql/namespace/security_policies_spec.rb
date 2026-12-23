# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.namespace(fullPath).securityPolicies', feature_category: :security_policy_management do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:other_project) { create(:project, :private, group: group) }
  let_it_be(:policy_management_project) { create(:project, :repository, group: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:non_member) { create(:user) }
  let_it_be(:commit) { create(:commit, committed_date: Time.zone.now) }

  let_it_be(:project_policy_configuration) do
    create(:security_orchestration_policy_configuration,
      project: project, security_policy_management_project: policy_management_project)
  end

  let_it_be(:group_policy_configuration) do
    create(:security_orchestration_policy_configuration, :namespace,
      namespace: group, security_policy_management_project: policy_management_project)
  end

  let(:policy_yaml) do
    build(:orchestration_policy_yaml, scan_execution_policy: [
      build(:scan_execution_policy, name: 'Unscoped policy'),
      build(:scan_execution_policy, name: 'Scoped policy',
        policy_scope: { projects: { including: [{ id: other_project.id }] } })
    ])
  end

  let(:current_user) { developer }

  before do
    stub_licensed_features(security_orchestration_policies: true)
    allow_next_instance_of(Repository) do |repository|
      allow(repository).to receive_messages(blob_data_at: policy_yaml, last_commit_for_path: commit)
    end
  end

  def policy_nodes(container, full_path, variables = {})
    post_graphql(query_for(container), current_user: current_user,
      variables: variables.merge(fullPath: full_path))

    expect(graphql_errors).to be_nil

    graphql_data_at(container, :securityPolicies, :nodes)
  end

  def namespace_data(full_path)
    post_graphql(query_for(:namespace), current_user: current_user, variables: { fullPath: full_path })

    graphql_data['namespace']
  end

  def field_nodes(container, field)
    post_graphql(
      "query($fullPath: ID!) { #{container}(fullPath: $fullPath) { #{field} { nodes { name } } } }",
      current_user: current_user, variables: { fullPath: project.full_path })

    expect(graphql_errors).to be_nil

    graphql_data_at(container, field, :nodes)
  end

  def query_for(container)
    <<~QUERY
      query($fullPath: ID!, $relationship: SecurityPolicyRelationType, $includeUnscoped: Boolean) {
        #{container}(fullPath: $fullPath) {
          securityPolicies(relationship: $relationship, includeUnscoped: $includeUnscoped) {
            nodes { name editPath }
          }
        }
      }
    QUERY
  end

  def edit_path_for(container, name)
    id = CGI.escape(name)
    type = 'scan_execution_policy'

    if container.is_a?(Group)
      Gitlab::Routing.url_helpers.edit_group_security_policy_url(container, id: id, type: type)
    else
      Gitlab::Routing.url_helpers.edit_project_security_policy_url(container, id: id, type: type)
    end
  end

  def node(container, name)
    { 'name' => name, 'editPath' => edit_path_for(container, name) }
  end

  describe 'on a project path' do
    describe 'parity with Query.project(fullPath).securityPolicies' do
      where(:relationship, :include_unscoped) do
        'DIRECT'         | true
        'DIRECT'         | false
        'INHERITED'      | true
        'INHERITED'      | false
        'INHERITED_ONLY' | true
        'INHERITED_ONLY' | false
        'DESCENDANT'     | true
        'DESCENDANT'     | false
      end

      with_them do
        let(:variables) { { relationship: relationship, includeUnscoped: include_unscoped } }

        it 'returns the same non-empty policies as the project query' do
          project_nodes = policy_nodes(:project, project.full_path, variables)
          namespace_nodes = policy_nodes(:namespace, project.full_path, variables)

          expect(project_nodes).not_to be_empty
          expect(namespace_nodes).to eq(project_nodes)
        end
      end
    end

    context 'with relationship INHERITED' do
      it "returns the project's own policies and the group's policies" do
        nodes = policy_nodes(:namespace, project.full_path, relationship: 'INHERITED', includeUnscoped: true)

        expect(nodes).to include(node(project, 'Unscoped policy'), node(group, 'Unscoped policy'))
      end

      context 'with includeUnscoped false' do
        it 'omits the group policy scoped to another project' do
          nodes = policy_nodes(:namespace, project.full_path, relationship: 'INHERITED', includeUnscoped: false)

          expect(nodes).to include(node(group, 'Unscoped policy'))
          expect(nodes).not_to include(node(group, 'Scoped policy'))
        end
      end

      context 'with includeUnscoped true' do
        it 'includes the group policy scoped to another project' do
          nodes = policy_nodes(:namespace, project.full_path, relationship: 'INHERITED', includeUnscoped: true)

          expect(nodes).to include(node(group, 'Scoped policy'))
        end
      end
    end

    context 'when the user is a reporter of the project' do
      let(:current_user) { reporter }

      it 'returns an empty list without errors' do
        expect(policy_nodes(:namespace, project.full_path)).to eq([])
      end
    end

    context 'when the licensed feature is not available' do
      before do
        stub_licensed_features(security_orchestration_policies: false)
      end

      it 'returns an empty list without errors' do
        expect(policy_nodes(:namespace, project.full_path)).to eq([])
      end
    end

    context 'when the user has no access to the private project' do
      let(:current_user) { non_member }

      it 'returns no namespace' do
        expect(namespace_data(project.full_path)).to be_nil
      end
    end

    context 'when the user is anonymous' do
      let(:current_user) { nil }

      it 'returns no namespace' do
        expect(namespace_data(project.full_path)).to be_nil
      end
    end
  end

  describe 'other policy fields on a project path' do
    let(:policy_yaml) do
      build(:orchestration_policy_yaml,
        scan_execution_policy: [build(:scan_execution_policy, name: 'Scan execution policy')],
        approval_policy: [build(:approval_policy, name: 'Approval policy')],
        pipeline_execution_policy: [build(:pipeline_execution_policy, name: 'Pipeline execution policy')],
        pipeline_execution_schedule_policy: [build(:pipeline_execution_schedule_policy, name: 'Schedule policy')],
        vulnerability_management_policy: [build(:vulnerability_management_policy, name: 'Vulnerability policy')])
    end

    where(:field) do
      %w[
        scanExecutionPolicies
        pipelineExecutionPolicies
        pipelineExecutionSchedulePolicies
        scanResultPolicies
        approvalPolicies
        vulnerabilityManagementPolicies
      ]
    end

    with_them do
      it 'returns the same non-empty policies as the project query' do
        project_nodes = field_nodes(:project, field)

        expect(project_nodes).not_to be_empty
        expect(field_nodes(:namespace, field)).to eq(project_nodes)
      end

      context 'when the user has no access to the private project' do
        let(:current_user) { non_member }

        it 'returns no namespace' do
          post_graphql(
            "query($fullPath: ID!) { namespace(fullPath: $fullPath) { #{field} { nodes { name } } } }",
            current_user: current_user, variables: { fullPath: project.full_path })

          expect(graphql_data['namespace']).to be_nil
        end
      end
    end
  end

  describe 'on a group path' do
    it 'returns the same policies as the group query' do
      group_nodes = policy_nodes(:group, group.full_path, relationship: 'DIRECT')
      namespace_nodes = policy_nodes(:namespace, group.full_path, relationship: 'DIRECT')

      expect(group_nodes).to contain_exactly(node(group, 'Unscoped policy'), node(group, 'Scoped policy'))
      expect(namespace_nodes).to eq(group_nodes)
    end
  end
end
