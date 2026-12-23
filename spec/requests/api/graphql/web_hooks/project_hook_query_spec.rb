# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying for a project hook', feature_category: :webhooks do
  include GraphqlHelpers

  let_it_be(:project_hook) do
    create(:project_hook, :url_variables, custom_headers: { 'X-Custom-Header' => 'value' })
  end

  let_it_be(:user) { create(:user) }
  let_it_be(:current_user) { user }

  let(:hook_fields) { 'id' }
  let(:query) do
    graphql_query_for(
      'project',
      { 'fullPath' => project_hook.project.full_path },
      <<~GRAPHQL
        webhook(id: "#{GitlabSchema.id_from_object(project_hook)}") {
          #{hook_fields}
        }
      GRAPHQL
    )
  end

  context 'when the user is authorized' do
    before_all do
      project_hook.project.add_maintainer(current_user)
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it 'returns the project hook' do
      response_id = graphql_data_at('project', 'webhook', 'id')

      expect(response_id).to eq(global_id_of(project_hook).to_s)
    end
  end

  context 'when the user is not authorized' do
    before_all do
      project_hook.project.add_developer(current_user)
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it 'does not return the project hook' do
      response_id = graphql_data_at('project', 'webhook')

      expect(response_id).to be_nil
    end
  end

  context 'with a granular personal access token' do
    let_it_be(:maintainer) { create(:user, maintainer_of: project_hook.project) }

    let(:user) { maintainer }
    let(:boundary_object) { project_hook.project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_webhook]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project webhook] }
    end

    context 'when the token authorizes the project and its webhooks' do
      let(:pat) do
        permissions = [:read_project, :read_webhook].map do |permission|
          ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
        end

        create(:granular_pat, user: maintainer, boundary: ::Authz::Boundary.for(project_hook.project),
          permissions: permissions)
      end

      it 'returns the webhook', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:project, :webhook, :id)).to eq(global_id_of(project_hook).to_s)
      end
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_webhook] do
      let(:hook_fields) { 'customHeaders { key }' }
      let(:skipped_data_path) { %i[project webhook customHeaders key] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_webhook] do
      let(:hook_fields) { 'urlVariables { key }' }
      let(:skipped_data_path) { %i[project webhook urlVariables key] }
    end
  end
end
