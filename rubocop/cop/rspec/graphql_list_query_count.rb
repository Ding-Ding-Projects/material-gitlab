# frozen_string_literal: true

require_relative 'api_list_query_count'

module RuboCop
  module Cop
    module RSpec
      # Flags a GraphQL request spec that queries a list (`nodes`, `edges`, or a `first:` or `last:` page size)
      # but never counts queries. It checks per file, not per field. It skips specs that only send mutations,
      # and `.rubocop.yml` excludes specs in `mutations/` directories, because the N+1 check repeats the request.
      #
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/629103
      #
      # @example
      #
      #   # bad
      #   RSpec.describe 'getting project issues' do
      #     let(:query) { graphql_query_for(:project, { full_path: path }, 'issues { nodes { id } }') }
      #
      #     it 'returns the issues' do
      #       post_graphql(query, current_user: user)
      #     end
      #   end
      #
      #   # good
      #   RSpec.describe 'getting project issues' do
      #     let(:query) { graphql_query_for(:project, { full_path: path }, 'issues { nodes { id } }') }
      #
      #     def execute_query
      #       post_graphql(query, current_user: user)
      #     end
      #
      #     it_behaves_like 'N+1 query check' do
      #       let(:add_records) { -> { create_list(:issue, 2, project: project) } }
      #     end
      #   end
      class GraphqlListQueryCount < RuboCop::Cop::Base
        MSG = 'This spec queries a GraphQL list or connection but never counts queries. ' \
          "Add `it_behaves_like 'N+1 query check'` from " \
          '`spec/support/shared_examples/graphql/n_plus_one_query_examples.rb`. ' \
          'See https://docs.gitlab.com/development/api_graphql_styleguide/#testing-tips-and-tricks'

        QUERY_COUNT_MATCHERS = ApiListQueryCount::QUERY_COUNT_MATCHERS
        SHARED_EXAMPLE_METHODS = ApiListQueryCount::SHARED_EXAMPLE_METHODS
        QUERY_COUNT_HELPERS = %i[expect_no_n_plus_one_queries].to_set.freeze
        # Matches `first:`/`last:` as an argument (after `(` or `,`) whose value is a number, a variable or an
        # interpolation (the end of a string part). An alias such as `first: project { ... }` is neither.
        CONNECTION_TEXT = /\b(?:nodes|edges)\b|[(,]\s*(?:first|last):\s*(?:\d|\$|\z)/
        CONNECTION_SYMBOLS = %i[nodes edges].to_set.freeze
        CONNECTION_HELPERS = %i[query_nodes].to_set.freeze
        MUTATION_HELPERS = %i[graphql_mutation post_graphql_mutation].to_set.freeze

        # @!method n_plus_one_shared_example?(node)
        def_node_matcher :n_plus_one_shared_example?, <<~PATTERN
          (send nil? SHARED_EXAMPLE_METHODS (str /N\\+1/i) ...)
        PATTERN

        # @!method query_recorder?(node)
        def_node_matcher :query_recorder?, <<~PATTERN
          (const {nil? (const {nil? cbase} :ActiveRecord)} :QueryRecorder)
        PATTERN

        def on_new_investigation
          root = processed_source.ast
          return unless root
          return if mutation_only?(root)
          return if root.each_node(:send, :const).any? { |node| counts_queries?(node) }

          offense_node = root.each_node(:str, :sym, :send).find { |node| connection_node?(node) }
          add_offense(offense_node) if offense_node
        end

        private

        def mutation_only?(root)
          method_names = root.each_node(:send).map(&:method_name)

          method_names.any? { |name| MUTATION_HELPERS.include?(name) } && method_names.exclude?(:post_graphql)
        end

        def connection_node?(node)
          case node.type
          when :str then node.value.valid_encoding? && CONNECTION_TEXT.match?(node.value)
          when :sym then CONNECTION_SYMBOLS.include?(node.value)
          else CONNECTION_HELPERS.include?(node.method_name)
          end
        end

        def counts_queries?(node)
          return query_recorder?(node) if node.const_type?

          QUERY_COUNT_MATCHERS.include?(node.method_name) || QUERY_COUNT_HELPERS.include?(node.method_name) ||
            n_plus_one_shared_example?(node)
        end
      end
    end
  end
end
