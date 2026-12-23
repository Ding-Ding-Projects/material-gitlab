# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      # Shared by the project memory GraphQL services.
      module ProjectMemoryService
        extend ActiveSupport::Concern

        include ::Mcp::Tools::DuoWorkflows::Availability

        PROJECT_ID_PROPERTY = {
          type: 'string',
          description: 'ID or full path of the project, for example gitlab-org/gitlab.'
        }.freeze

        # @note The flag takes a user so the tool list can check without a project.
        #   The beta opt-in gate (StageCheck) requires a project and runs at execution time
        #   via the project policy, not here.
        def available?(current_user)
          super && ::Feature.enabled?(:project_memory, current_user.authorization_user)
        end
      end
    end
  end
end
