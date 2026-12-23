# frozen_string_literal: true

module ResolvesOrchestrationPolicy
  extend ActiveSupport::Concern

  included do
    include Gitlab::Graphql::Authorize::AuthorizeResource

    calls_gitaly!

    def ready?(**args)
      return false, [] unless project

      super
    end

    private

    # @note Policies are configured and scoped on the project, never on its project namespace.
    def project
      object.is_a?(::Namespaces::ProjectNamespace) ? object.project : object
    end

    def container
      project
    end
  end
end
