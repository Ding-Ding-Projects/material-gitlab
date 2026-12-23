# frozen_string_literal: true

module Types
  module Ai
    module Governance
      # Exposes identifiers only, so a reader of the link needs `:read_agent_artifacts` but not
      # `:read_duo_workflow`, and gets no transcript, checkpoint or goal content.
      class SessionLinkedSessionType < ::Types::BaseObject
        graphql_name 'AiGovernanceLinkedSession'
        description 'GitLab Duo session that another AI governance session is linked to.'

        authorize :read_agent_artifacts
        authorize_granular_token skip_reason: :parent_authorizes
        feature_category :compliance_management

        field :id, ::Types::GlobalIDType[::Ai::DuoWorkflows::Workflow],
          null: false,
          description: 'Global ID of the session.'

        field :flow_type, GraphQL::Types::String,
          null: true,
          method: :workflow_definition,
          description: 'Flow type of the session, for example `chat`.'

        field :web_path, GraphQL::Types::String,
          null: true,
          description: 'Path of the session page. Null for sessions without a project.'

        def web_path
          return unless object.project

          ::Gitlab::Routing.url_helpers.project_automate_agent_session_path(object.project, object.id)
        end
      end
    end
  end
end
