# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'query Jira service', feature_category: :system_access do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:project) { create(:project) }
  let_it_be(:jira_integration) { create(:jira_integration, project: project) }
  let_it_be(:bugzilla_integration) { create(:bugzilla_integration, project: project) }
  let_it_be(:redmine_integration) { create(:redmine_integration, project: project) }

  let(:query) do
    %(
      query {
        project(fullPath: "#{project.full_path}") {
          services {
            nodes {
              type
              active
            }
          }
        }
      }
    )
  end

  let(:services) { graphql_data.dig('project', 'services', 'nodes') }

  it_behaves_like 'unauthorized users cannot read services'

  context 'when user can access project services' do
    before_all do
      project.add_maintainer(current_user)
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it_behaves_like 'a working graphql query'

    it 'retuns list of jira imports' do
      service_types = services.map { |s| s['type'] }

      expect(service_types).to match_array(%w[BugzillaService JiraService RedmineService])
    end
  end

  context 'with a granular personal access token' do
    let_it_be(:maintainer) { create(:user, maintainer_of: project) }

    let(:user) { maintainer }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_integration]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project services] }
    end

    context 'when the token authorizes the project and its integrations' do
      let(:pat) do
        permissions = [:read_project, :read_integration].map do |permission|
          ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
        end

        create(:granular_pat, user: maintainer, boundary: ::Authz::Boundary.for(project), permissions: permissions)
      end

      it 'returns the integrations of every service type', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:project, :services, :nodes, :type))
          .to match_array(%w[BugzillaService JiraService RedmineService])
      end
    end
  end
end
