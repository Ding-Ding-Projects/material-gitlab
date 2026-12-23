# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # rubocop: disable Graphql/AuthorizeTypes -- the resolver authorizes the group and the caller
    class RoleGroupImportPreviewRowType < BaseObject
      graphql_name 'ArtifactCentralRoleGroupImportPreviewRow'
      description 'One member on one resource in a group import preview.'
      feature_category :artifact_registry

      authorize_granular_token permissions: :read_artifact_central_role_assignment,
        boundary: :instance, boundary_type: :instance

      field :user, ::Types::UserType,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'User of the member. `null` for a pending invitation.'

      field :resource_id, GraphQL::Types::String,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'UUID of the Artifact Central resource the row applies to.'

      field :access_level, ::Types::AccessLevelEnum,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'Highest GitLab role of the member in the group or its ancestors.'

      field :existing_role, ::Types::ArtifactRegistry::RoleEnum,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'Highest Artifact Central role the user holds on the resource, directly or on the ' \
          'namespace. `null` when they hold none, and on rows skipped as `INVITE`, `BOT`, `BLOCKED`, ' \
          '`NOT_IN_ORGANIZATION`, or `ORGANIZATION_OWNER`, whose roles the preview does not read.'

      field :proposed_role, ::Types::ArtifactRegistry::RoleEnum,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'Role the import would grant. `null` when the row is skipped.'

      field :skip_reason, ::Types::ArtifactRegistry::RoleGroupImportSkipReasonEnum,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'Reason the import skips the row. `null` when the import grants `proposedRole`.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
