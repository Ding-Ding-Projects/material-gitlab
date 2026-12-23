# frozen_string_literal: true

module Types
  module Ai
    module Governance
      class SessionWorkflowLinkType < SessionLinkBaseType # rubocop:disable Graphql/AuthorizeTypes -- parent field authorizes :read_agent_artifacts
        graphql_name 'AiGovernanceSessionWorkflowLink'
        description 'Link between an AI governance session and another GitLab Duo session.'

        feature_category :compliance_management

        # `resource_parent` of the policy is the project or the namespace.
        PRELOADS = [{ project: ::Types::Ai::Governance::SessionType::PROJECT_PRELOADS }, :namespace].freeze

        field :link_type, ::Types::Ai::DuoWorkflows::WorkflowWorkflowLinkTypeEnum,
          null: false,
          description: 'How the linked session relates to the session.'

        field :linked_session, ::Types::Ai::Governance::SessionLinkedSessionType,
          null: true,
          description: 'Earlier session that the session was restarted from. Null when the current user cannot read it.'

        def linked_session
          ::Gitlab::Graphql::Loaders::BatchModelLoader.new(
            ::Ai::DuoWorkflows::Workflow, object.linked_workflow_id, PRELOADS
          ).find
        end
      end
    end
  end
end
