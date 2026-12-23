# frozen_string_literal: true

module Types
  module Projects
    module Services
      # TODO: Remove in 17.0, see https://gitlab.com/gitlab-org/gitlab/-/merge_requests/108418
      class JiraServiceType < BaseObject
        graphql_name 'JiraService'

        implements Types::Projects::ServiceType

        authorize :read_integration

        authorize_granular_token permissions: :read_integration, boundary: :project, boundary_type: :project

        field :projects,
          Types::Projects::Services::JiraProjectType.connection_type,
          null: true,
          description: 'List of all Jira projects fetched through Jira REST API.',
          resolver: Resolvers::Projects::JiraProjectsResolver
      end
    end
  end
end
