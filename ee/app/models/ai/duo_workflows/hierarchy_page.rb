# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class HierarchyPage
      def initialize(scope:, project_ids:, namespace_ids:, limit:, statuses: nil)
        @scope = scope
        @project_ids = project_ids
        @namespace_ids = namespace_ids
        @limit = limit
        @statuses = statuses&.uniq
      end

      def execute
        project_arm = model.from(project_walk, model.table_name).select(columns).limit(limit)
        namespace_arm = namespace_scope.where('duo_workflows_workflows.namespace_id = ANY(ARRAY(?))', namespace_ids)
          .select(columns).limit(limit)

        model.from_union([project_arm, namespace_arm], remove_duplicates: false, remove_order: false)
          .order(scope.order_values)
      end

      private

      attr_reader :scope, :project_ids, :namespace_ids, :limit, :statuses

      def model
        ::Ai::DuoWorkflows::Workflow
      end

      def columns
        model.column_names.map { |column| model.arel_table[column] }
      end

      def namespace_scope
        statuses.blank? ? scope : scope.in_statuses(statuses)
      end

      def project_walk
        ::Gitlab::Pagination::Keyset::InOperatorOptimization::QueryBuilder.new(
          scope: scope,
          array_scope: array_scope,
          array_mapping_scope: array_mapping_scope,
          finder_query: model.method(:in_optimization_finder_query)
        ).execute
      end

      def array_scope
        return project_ids if statuses.blank?

        status_values = Arel::Nodes::Grouping.new(Arel::Nodes::ValuesList.new(statuses.map { |status| [status] }))
          .as('status_values (status)')

        ::Project.from("(#{project_ids.to_sql}) projects, #{status_values.to_sql}")
          .select(:id, Arel.sql('status_values.status').as('status'))
      end

      def array_mapping_scope
        return model.method(:in_optimization_array_mapping_scope) if statuses.blank?

        ->(project_id_expression, status_expression) do
          model.where(model.arel_table[:project_id].eq(project_id_expression))
            .where(model.arel_table[:status].eq(status_expression))
        end
      end
    end
  end
end
