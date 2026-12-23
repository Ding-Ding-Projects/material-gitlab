# frozen_string_literal: true

module Gitlab
  module Database
    module UpgradeEstimate
      class MigrationClassifier
        # Lists the helper calls that `up` or `change` can reach. A helper call has no receiver, or
        # `self`, and is not a method of the migration class. Calls to methods of the class are followed.
        # A call inside a conditional, or after a `return`, is marked as conditional.
        # A call of the block variable of `create_table` or `change_table` is a helper call too, named `t.index`,
        # `t.references` or `t.<type>`, and with the table as its first argument. Only `t.index`,
        # `t.references` and `t.belongs_to`, and a column with the option `index:`, have one.
        class CallWalker
          # Rails runs `change` when a migration has both.
          ENTRY_POINTS = %i[change up].freeze
          CONDITIONAL_NODES = [
            Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::AndNode, Prism::OrNode
          ].freeze

          TABLE_BLOCK_HELPERS = %i[create_table change_table].freeze
          TABLE_METHODS = %i[index references belongs_to].freeze

          # `table` is the table argument of the `create_table` or `change_table` that holds the call, if any,
          # and `created` is true for a `create_table`.
          HelperCall = Struct.new(:node, :conditional, :table, :created) do
            def name
              table ? :"t.#{node.name}" : node.name
            end

            def arguments
              [*table, *node.arguments&.arguments]
            end
          end

          def initialize(source)
            @source = source
          end

          def calls
            entry_point = ENTRY_POINTS.find { |name| source.method?(name) }

            [].tap { |found| visit(source.method_body(entry_point), found, false, [entry_point], {}) }
          end

          private

          attr_reader :source

          # `tables` maps the name of the block variable of each enclosing `create_table` or `change_table`
          # to its table argument.
          def visit(node, found, conditional, followed, tables)
            case node
            when nil then nil
            when Prism::CallNode then visit_call(node, found, conditional, followed, tables)
            when Prism::StatementsNode then visit_statements(node, found, conditional, followed, tables)
            when *CONDITIONAL_NODES then visit_children(node, found, true, followed, tables)
            else visit_children(node, found, conditional, followed, tables)
            end
          end

          def visit_children(node, found, conditional, followed, tables)
            node.compact_child_nodes.each { |child| visit(child, found, conditional, followed, tables) }
          end

          def visit_statements(node, found, conditional, followed, tables)
            node.body.each do |statement|
              visit(statement, found, conditional, followed, tables)
              # A `return` in a statement can end the method before the statements after it run.
              conditional ||= returns?(statement)
            end
          end

          def returns?(node)
            node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { |child| returns?(child) }
          end

          def visit_call(node, found, conditional, followed, tables)
            node.compact_child_nodes.each do |child|
              visit(child, found, conditional, followed, child.equal?(node.block) ? block_tables(node, tables) : tables)
            end

            table, created = tables[block_variable(node.receiver)]

            if table && (TABLE_METHODS.include?(node.name) || indexed_column?(node))
              found << HelperCall.new(node, conditional, table, created)
            elsif receiverless?(node)
              visit_receiverless_call(node, found, conditional, followed)
            end
          end

          def indexed_column?(node)
            options = node.arguments&.arguments&.last

            options.is_a?(Prism::KeywordHashNode) && options.elements.any? do |element|
              key = element.key if element.is_a?(Prism::AssocNode)
              key.is_a?(Prism::SymbolNode) && key.unescaped == "index"
            end
          end

          def visit_receiverless_call(node, found, conditional, followed)
            if follow?(node.name)
              # A method that is already being followed calls itself, directly or through another method.
              return if followed.include?(node.name)

              visit(source.method_body(node.name), found, conditional, followed + [node.name], {})
            else
              found << HelperCall.new(node, conditional)
            end
          end

          def block_tables(node, tables)
            parameters = node.block.parameters if node.block.is_a?(Prism::BlockNode)
            return tables unless parameters.is_a?(Prism::BlockParametersNode)

            variables = (parameters.parameters&.requireds || []).map do |parameter|
              parameter.name if parameter.is_a?(Prism::RequiredParameterNode)
            end
            tables = tables.except(*variables.compact)
            return tables unless receiverless?(node) && TABLE_BLOCK_HELPERS.include?(node.name) && variables.first

            tables.merge(variables.first => [node.arguments&.arguments&.first, node.name == :create_table])
          end

          def receiverless?(node)
            node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          end

          def block_variable(receiver)
            receiver.name if receiver.is_a?(Prism::LocalVariableReadNode)
          end

          # @note A method that overrides a helper reaches the helper with `super`,
          #   so its call counts as a call of the helper.
          def follow?(name)
            return false if KNOWN_HELPERS.include?(name)

            source.method?(name)
          end
        end
      end
    end
  end
end
