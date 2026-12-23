# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Artifact Central role group import preview', feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:current_organization) { create(:organization) }
  let_it_be(:namespace_mapping) { create(:artifact_registry_namespace_mapping, organization: current_organization) }
  let_it_be(:current_user) { create(:user, :organization_owner, organization: current_organization) }
  let_it_be(:group) { create(:group, organization: current_organization, owners: current_user) }
  let_it_be(:developer) { create(:user, organization: current_organization, developer_of: group) }

  let(:namespace_id) { namespace_mapping.ar_namespace_id }
  let(:arguments) { { groupId: group.to_global_id.to_s, resourceIds: [namespace_id] } }
  let(:fields) do
    <<~FIELDS
      assignmentCount maxAssignments limitExceeded message
      rows { user { username } resourceId accessLevel existingRole proposedRole skipReason }
    FIELDS
  end

  let(:query) { graphql_query_for(:artifact_central_role_group_import_preview, arguments, fields) }

  before do
    allow_next_instance_of(ArtifactRegistry::LookupInheritedRolesService) do |service|
      allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: { inherited_roles: {} }))
    end
  end

  def preview
    graphql_data_at(:artifact_central_role_group_import_preview)
  end

  it 'returns one row per member with the proposed role or a skip reason', :aggregate_failures do
    post_graphql(query, current_user: current_user)

    expect_graphql_errors_to_be_empty
    expect(preview).to include(
      'assignmentCount' => 2, 'maxAssignments' => 1000, 'limitExceeded' => false, 'message' => nil
    )
    expect(preview['rows']).to contain_exactly(
      {
        'user' => { 'username' => current_user.username }, 'resourceId' => namespace_id, 'accessLevel' => 'OWNER',
        'existingRole' => nil, 'proposedRole' => nil, 'skipReason' => 'ORGANIZATION_OWNER'
      },
      {
        'user' => { 'username' => developer.username }, 'resourceId' => namespace_id, 'accessLevel' => 'DEVELOPER',
        'existingRole' => nil, 'proposedRole' => 'ARTIFACT_CONTRIBUTOR', 'skipReason' => nil
      }
    )
  end

  it 'does not add database queries per member' do
    post_graphql(query, current_user: current_user)
    control = ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: current_user) }

    create_list(:user, 2, organization: current_organization, developer_of: group)

    expect { post_graphql(query, current_user: current_user) }.not_to exceed_all_query_limit(control)
    expect(preview['rows'].size).to eq(4)
  end

  context 'when the import is over the limit' do
    before do
      stub_const('ArtifactRegistry::GroupImportPreviewService::MAX_ASSIGNMENTS', 1)
    end

    it 'returns no rows and says what to do', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(preview).to include('limitExceeded' => true, 'rows' => [])
      expect(preview['message']).to include('Pick a subgroup or fewer repositories.')
    end
  end

  context 'with a role above Artifact Manager' do
    let(:arguments) { super().merge(role: :ARTIFACT_ADMIN) }

    it 'returns an invalid request error', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(preview).to be_nil
      expect(graphql_errors.first['extensions']).to include('code' => 'invalid_request')
    end
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(artifact_registry_group_import: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: current_user)

      expect(preview).to be_nil
    end
  end

  context 'when the user cannot read the group members' do
    let_it_be(:other_group) { create(:group, :private, organization: current_organization) }
    let(:arguments) { super().merge(groupId: other_group.to_global_id.to_s) }

    it 'returns a resource not available error', :aggregate_failures do
      post_graphql(query, current_user: create(:user, organization: current_organization))

      expect(preview).to be_nil
      expect(graphql_errors.first['message']).to eq(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  context 'when the group does not exist' do
    let(:arguments) { super().merge(groupId: "gid://gitlab/Group/#{non_existing_record_id}") }

    it 'returns a resource not available error', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(preview).to be_nil
      expect(graphql_errors.first['message']).to eq(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  context 'when the group is public but in another organization' do
    let_it_be(:other_group) { create(:group, :public, organization: create(:organization)) }
    let(:arguments) { super().merge(groupId: other_group.to_global_id.to_s) }

    it 'returns a not found error and reads no roles', :aggregate_failures do
      expect(ArtifactRegistry::LookupInheritedRolesService).not_to receive(:new)

      post_graphql(query, current_user: current_user)

      expect(preview).to be_nil
      expect(graphql_errors.first['extensions']).to include('code' => 'denied')
    end
  end

  context 'when the user cannot manage Artifact Central access' do
    it 'returns a denied error', :aggregate_failures do
      post_graphql(query, current_user: developer)

      expect(preview).to be_nil
      expect(graphql_errors.first['extensions']).to include('code' => 'denied')
    end
  end

  context 'when signed out' do
    it 'returns null' do
      post_graphql(query)

      expect(preview).to be_nil
    end
  end

  context 'with granular token permissions' do
    let(:fields) { 'assignmentCount rows { resourceId proposedRole }' }

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_member,
      additional_boundaries: { instance: :read_artifact_central_role_assignment } do
      let(:user) { current_user }
      let(:boundary_object) { group }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    end
  end
end
