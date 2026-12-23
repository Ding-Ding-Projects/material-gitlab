# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module Role
      class Base < ::Mutations::BaseMutation # rubocop:disable GraphQL/GraphqlName -- abstract base; concrete mutations declare their own graphql_name
        include ::ArtifactRegistry::ChecksAvailability
        include ::ArtifactRegistry::VerifiesRequestedOrganization

        def ready?(**args)
          ensure_artifact_registry_available!

          super
        end

        private

        def artifact_registry_organization
          context[:current_organization]
        end
      end
    end
  end
end
