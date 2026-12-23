# frozen_string_literal: true

module EE
  module Types
    module PermissionTypes
      module WorkItem # rubocop:disable Gitlab/BoundedContexts -- Types::WorkItem is CE class
        extend ActiveSupport::Concern

        prepended do
          field :blocked_work_items, GraphQL::Types::Boolean, null: true,
            description: 'If `true`, the user can perform `blocked_work_items` on the work item.'

          ability_field :generate_work_item_agent_plan,
            experiment: { milestone: '19.7' },
            description: 'If `true`, the user can generate a workplan for the work item. ' \
              'Use on single work item queries, as it is evaluated per project.'

          ability_field :create_work_item_decision,
            feature_category: :team_planning,
            experiment: { milestone: '19.8' },
            description: 'If `true`, the user can create a decision in the decision log of the work item. ' \
              'Does not check licensing or feature availability. Check that the decision log widget is present.'

          def blocked_work_items
            object.namespace&.feature_available?(:blocked_work_items)
          end
        end
      end
    end
  end
end
