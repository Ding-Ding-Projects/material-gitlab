# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Artifact Central GraphQL with an X-GitLab-Organization-ID header', :without_current_organization,
  feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:current_organization) { create(:organization) }
  let_it_be(:namespace_mapping) { create(:artifact_registry_namespace_mapping, organization: current_organization) }
  let_it_be(:current_user) { create(:user, organization: current_organization) }
  let_it_be(:assignee) { create(:user, organization: current_organization) }
  let_it_be(:group) { create(:group, organization: current_organization) }

  let(:header_name) { Gitlab::Current::Organization::HTTP_HEADER }
  let(:headers) { { header_name => header_value } }
  let(:params) { {} }
  let(:client) { instance_double(ArtifactRegistry::Client) }

  let(:delete_mutation) { graphql_mutation(:artifact_central_repository_delete, { 'name' => 'my-repo' }) }
  let(:resource_id) { '019ed9d4-0000-7000-8000-000000000000' }
  let(:assignment) { { 'assigneeId' => assignee.to_global_id.to_s, 'resourceId' => resource_id } }
  let(:grant_mutation) { graphql_mutation(:artifact_central_role_grant, assignment.merge('role' => 'ARTIFACT_VIEWER')) }
  let(:other_role_mutations) do
    {
      artifact_central_role_revoke: [graphql_mutation(:artifact_central_role_revoke, assignment),
        ::ArtifactRegistry::RevokeRoleAssignmentsService],
      artifact_central_role_bulk_grant: [
        graphql_mutation(:artifact_central_role_bulk_grant,
          { 'assignments' => [assignment.merge('role' => 'ARTIFACT_VIEWER')] }),
        ::ArtifactRegistry::GrantRoleAssignmentsService
      ],
      artifact_central_role_bulk_revoke: [
        graphql_mutation(:artifact_central_role_bulk_revoke, { 'revocations' => [assignment] }),
        ::ArtifactRegistry::RevokeRoleAssignmentsService
      ]
    }
  end

  let(:role_assignments_query) do
    graphql_query_for(:artifact_central_role_assignments, { resourceIds: [Gitlab::Utils.uuid_v7] }, 'nodes { role }')
  end

  def post_request(query, variables: nil)
    post_graphql(query, current_user: current_user, variables: variables, headers: headers, params: params)
  end

  def post_mutation(mutation)
    post_request(mutation.query, variables: mutation.variables)
  end

  before do
    current_organization.clear_memoization(:artifact_registry_client)
    allow(ArtifactRegistry::Client).to receive(:new).and_return(client)
    allow(client).to receive(:namespace).and_return(
      ArtifactRegistry::Namespace.new('id' => namespace_mapping.ar_namespace_id, 'slug' => 'handle',
        'status' => 'active')
    )
  end

  shared_examples 'refuses the request without acting' do
    it 'refuses a repository mutation', :aggregate_failures do
      expect(client).not_to receive(:delete_repository)

      post_mutation(delete_mutation)

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end

    it 'refuses a role mutation', :aggregate_failures do
      expect(::ArtifactRegistry::GrantRoleAssignmentsService).not_to receive(:new)

      post_mutation(grant_mutation)

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end

    it 'refuses the revoke and bulk role mutations', :aggregate_failures do
      other_role_mutations.each_value do |mutation, service|
        expect(service).not_to receive(:new)

        post_mutation(mutation)

        expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
      end
    end

    it 'refuses the role assignments lookup', :aggregate_failures do
      expect(::ArtifactRegistry::LookupRoleAssignmentsService).not_to receive(:new)

      post_request(role_assignments_query)

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  shared_examples 'runs the request normally' do
    it 'runs a repository mutation', :aggregate_failures do
      expect(client).to receive(:delete_repository).with(slug: 'handle', name: 'my-repo').and_return(true)

      post_mutation(delete_mutation)

      expect(graphql_mutation_response(:artifact_central_repository_delete)['errors']).to be_empty
    end

    it 'runs a role mutation', :aggregate_failures do
      expect_next_instance_of(::ArtifactRegistry::GrantRoleAssignmentsService) do |service|
        expect(service).to receive(:execute).and_return(ServiceResponse.success)
      end

      post_mutation(grant_mutation)

      expect(graphql_mutation_response(:artifact_central_role_grant)['errors']).to be_empty
    end

    it 'runs the role assignments lookup', :aggregate_failures do
      expect_next_instance_of(::ArtifactRegistry::LookupRoleAssignmentsService) do |service|
        expect(service).to receive(:execute)
          .and_return(ServiceResponse.success(payload: { role_assignments: [], next_page_token: nil }))
      end

      post_request(role_assignments_query)

      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:artifact_central_role_assignments, :nodes)).to eq([])
    end
  end

  context 'when the URL names a group in another organization than the header' do
    let_it_be(:other_organization) { create(:organization) }

    let(:params) { { group_id: group.full_path } }
    let(:header_value) { other_organization.id.to_s }

    # The user can read both organizations, so only the mismatch check can refuse.
    before_all do
      create(:organization_user, organization: other_organization, user: current_user)
    end

    it_behaves_like 'refuses the request without acting'
  end

  context 'when the URL names a group and the header names no organization' do
    let(:params) { { group_id: group.full_path } }
    let(:header_value) { non_existing_record_id.to_s }

    it_behaves_like 'refuses the request without acting'
  end

  context 'when the URL names a group in the header organization' do
    let(:params) { { group_id: group.full_path } }
    let(:header_value) { current_organization.id.to_s }

    it_behaves_like 'runs the request normally'

    context 'with a leading zero in the header' do
      let(:header_value) { "0#{current_organization.id}" }

      it_behaves_like 'runs the request normally'
    end
  end

  context 'when the URL names a group and the header is not a number' do
    let(:params) { { group_id: group.full_path } }
    let(:header_value) { 'abc' }

    it_behaves_like 'refuses the request without acting'
  end

  context 'when the URL names a group and the header is zero' do
    let(:params) { { group_id: group.full_path } }
    let(:header_value) { '0' }

    it_behaves_like 'refuses the request without acting'
  end

  context 'when the URL names a group and the header is the organization id followed by letters' do
    let(:params) { { group_id: group.full_path } }
    let(:header_value) { "#{current_organization.id}abc" }

    it_behaves_like 'runs the request normally'
  end

  context 'when the header names the resolved organization' do
    let(:header_value) { current_organization.id.to_s }

    it_behaves_like 'runs the request normally'
  end

  context 'without the header' do
    let(:headers) { {} }

    it_behaves_like 'runs the request normally'
  end

  context 'when the header is blank' do
    let(:header_value) { '' }

    it_behaves_like 'runs the request normally'
  end
end
