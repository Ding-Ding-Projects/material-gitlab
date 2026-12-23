# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # rubocop: disable Graphql/AuthorizeTypes -- the resolver authorizes the group and the caller
    class RoleGroupImportPreviewType < BaseObject
      graphql_name 'ArtifactCentralRoleGroupImportPreview'
      description 'Preview of a one-time import of group members into Artifact Central roles.'
      feature_category :artifact_registry

      authorize_granular_token parent_authorizes: :read_member

      field :rows, [::Types::ArtifactRegistry::RoleGroupImportPreviewRowType, { null: true }],
        null: true,
        experiment: { milestone: '19.7' },
        description: 'One row per member per resource. Empty when `limitExceeded` is true. Each row is ' \
          '`null` for a fine-grained access token without the `read_artifact_registry_role_assignment` permission.'

      field :assignment_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'Number of members times the number of resources, skipped rows included. ' \
          'Members are counted only to just past `maxAssignments`, so a value over it is a lower bound.'

      field :max_assignments, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'Most assignments one import can cover.'

      field :limit_exceeded, GraphQL::Types::Boolean,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'Indicates `assignmentCount` is over `maxAssignments`, so the import cannot run.'

      field :message, GraphQL::Types::String,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'What to do when `limitExceeded` is true. `null` otherwise.'

      def max_assignments
        ::ArtifactRegistry::GroupImportPreviewService::MAX_ASSIGNMENTS
      end

      def message
        return unless object[:limit_exceeded]

        ::ArtifactRegistry::GroupImportPreviewService.limit_exceeded_message
      end
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
