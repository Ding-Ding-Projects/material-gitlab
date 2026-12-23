# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying for a group hook', feature_category: :webhooks do
  include GraphqlHelpers

  let_it_be(:group_hook) do
    create(:group_hook, :url_variables, custom_headers: { 'X-Custom-Header' => 'value' })
  end

  let_it_be(:user) { create(:user) }
  let_it_be(:current_user) { user }

  let(:hook_fields) { 'id' }

  def query
    graphql_query_for(
      'group',
      { 'fullPath' => group_hook.group.full_path },
      <<~GRAPHQL
        webhook(id: "#{GitlabSchema.id_from_object(group_hook)}") {
          #{hook_fields}
        }
      GRAPHQL
    )
  end

  context 'when the user is authorized' do
    before_all do
      group_hook.group.add_owner(current_user)
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it 'returns the group hook' do
      response_id = graphql_data_at('group', 'webhook', 'id')

      expect(response_id).to eq(global_id_of(group_hook).to_s)
    end
  end

  context 'when the user is not authorized' do
    before_all do
      group_hook.group.add_maintainer(current_user)
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it 'does not return the group hook' do
      response_id = graphql_data_at('group', 'webhook')

      expect(response_id).to be_nil
    end
  end

  context 'with a granular personal access token' do
    let_it_be(:owner) { create(:user, owner_of: group_hook.group) }

    let(:user) { owner }
    let(:boundary_object) { group_hook.group }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_group, :read_webhook]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
      let(:parent_data_path) { %i[group] }
      let(:field_data_path) { %i[group webhook] }
    end

    context 'when the token authorizes the group and its webhooks' do
      let(:pat) do
        permissions = [:read_group, :read_webhook].map do |permission|
          ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
        end

        create(:granular_pat, user: owner, boundary: ::Authz::Boundary.for(group_hook.group),
          permissions: permissions)
      end

      it 'returns the webhook', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:group, :webhook, :id)).to eq(global_id_of(group_hook).to_s)
      end
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_group, :read_webhook] do
      let(:hook_fields) { 'customHeaders { key }' }
      let(:skipped_data_path) { %i[group webhook customHeaders key] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_group, :read_webhook] do
      let(:hook_fields) { 'urlVariables { key }' }
      let(:skipped_data_path) { %i[group webhook urlVariables key] }
    end
  end
end
