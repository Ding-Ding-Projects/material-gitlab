# frozen_string_literal: true

module Types
  module Ai
    module DuoWorkflows
      class GroupEnablementType < Types::BaseObject # rubocop:disable Graphql/AuthorizeTypes -- parent is already authorized
        graphql_name 'DuoWorkflowGroupEnablement'
        description 'GitLab Duo Agent Platform foundational flow settings of a group.'
        feature_category :duo_agent_platform

        authorize_granular_token parent_authorizes: :read_group

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        field :foundational_flows_enabled, GraphQL::Types::Boolean,
          null: true,
          method: :duo_foundational_flows_enabled,
          experiment: { milestone: '19.8' },
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Indicates if GitLab Duo Agent Platform foundational flows are enabled for the group.'

        field :enabled_foundational_flows, [GraphQL::Types::String],
          null: true,
          experiment: { milestone: '19.8' },
          scopes: [:api, :read_api, :ai_workflows],
          description: 'References of the foundational flows enabled for the group, for example "code_review/v1".'

        def enabled_foundational_flows
          ::Ai::Catalog::FoundationalFlows::ContainerFlows.new(object).references
        end
      end
    end
  end
end
