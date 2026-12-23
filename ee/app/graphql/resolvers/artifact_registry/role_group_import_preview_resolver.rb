# frozen_string_literal: true

module Resolvers
  module ArtifactRegistry
    class RoleGroupImportPreviewResolver < ::Resolvers::BaseResolver
      include ::Gitlab::Graphql::Authorize::AuthorizeResource
      include ::ArtifactRegistry::MapsLookupErrors

      feature_category :artifact_registry

      extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1

      type ::Types::ArtifactRegistry::RoleGroupImportPreviewType, null: true

      authorize_granular_token permissions: :read_member, boundary_argument: :group_id, boundary_type: :group

      argument :group_id, ::Types::GlobalIDType[::Group],
        required: true,
        description: 'Global ID of the group whose direct and inherited members to import.'

      argument :resource_ids, [GraphQL::Types::String],
        required: true,
        validates: { length: { maximum: ::Types::BaseArgument::MAX_ARRAY_SIZE } },
        description: 'UUIDs of the Artifact Central resources to grant roles on: the namespace for the ' \
          "whole registry, or repositories. At most #{::Types::BaseArgument::MAX_ARRAY_SIZE}."

      argument :role, ::Types::ArtifactRegistry::RoleEnum,
        required: false,
        description: 'Role to give every member, at most `ARTIFACT_MANAGER`. When omitted, GitLab roles map ' \
          'to Artifact Central roles: Guest, Planner, Reporter, and Security Manager to ' \
          '`ARTIFACT_VIEWER`, Developer to `ARTIFACT_CONTRIBUTOR`, Maintainer and Owner to `ARTIFACT_MANAGER`.'

      def resolve(group_id:, resource_ids:, role: nil)
        organization = context[:current_organization]
        return unless current_user && organization
        return unless Feature.enabled?(:artifact_registry_group_import, organization)

        group = ::Gitlab::Graphql::Lazy.force(find_object(id: group_id))
        # Checked here, not with `authorize`, which must name the same permission as the token directive.
        raise_resource_not_available_error! unless group && Ability.allowed?(current_user, :read_group_member, group)

        result = ::ArtifactRegistry::GroupImportPreviewService.new(
          current_user: current_user,
          organization: organization,
          group: group,
          resource_ids: resource_ids,
          role: role
        ).execute

        raise_lookup_error!(result) if result.error?

        result.payload
      end
    end
  end
end
