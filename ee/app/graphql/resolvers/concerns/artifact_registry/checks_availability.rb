# frozen_string_literal: true

module ArtifactRegistry
  # Shared availability gate for the Artifact Central GraphQL surface.
  # Includers must expose the target organization via #artifact_registry_organization.
  module ChecksAvailability
    extend ActiveSupport::Concern

    private

    def artifact_registry_enabled?
      ::Feature.enabled?(:artifact_registry_ui, artifact_registry_organization)
    end

    def ensure_artifact_registry_available!(extensions: {}, disabled_extensions: extensions)
      unless artifact_registry_enabled?
        raise_resource_not_available_error!(
          ::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR,
          disabled_extensions
        )
      end

      return if Ability.allowed?(current_user, :read_artifact_central, artifact_registry_organization)

      raise_resource_not_available_error!(
        ::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR,
        extensions
      )
    end

    def artifact_registry_organization
      raise Gitlab::AbstractMethodError, "#{self.class} must implement #artifact_registry_organization"
    end
  end
end
