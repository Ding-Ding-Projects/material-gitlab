# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/rspec/graphql_list_query_count'

RSpec.describe RuboCop::Cop::RSpec::GraphqlListQueryCount, feature_category: :api do
  let(:file) { 'spec/requests/api/graphql/project/issues_spec.rb' }

  it 'flags a query that reads nodes but never counts queries' do
    expect_offense(<<~RUBY, file)
      let(:fields) { 'issues { nodes { id } }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a query in a heredoc' do
    expect_offense(<<~'RUBY', file)
      let(:query) do
        <<~GQL
          query { project(fullPath: "#{path}") { issues(first: 2) { id } } }
                                            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
        GQL
      end
    RUBY
  end

  it 'flags a query that paginates backwards with last:' do
    expect_offense(<<~RUBY, file)
      let(:fields) { 'issues(last: 2) { id }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a page size given as a variable' do
    expect_offense(<<~RUBY, file)
      let(:fields) { 'issues(first: $first) { id }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a page size given by interpolation' do
    expect_offense(<<~'RUBY', file)
      let(:fields) { "issues(first: #{page_size}) { id }" }
                      ^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a page size after another argument' do
    expect_offense(<<~RUBY, file)
      let(:fields) { 'issues(sort: CREATED_ASC, last: 5) { id }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'does not flag a field aliased as first' do
    expect_no_offenses(<<~RUBY, file)
      let(:fields) { 'first: project(fullPath: "a") { id } second: project(fullPath: "b") { id }' }
    RUBY
  end

  it 'does not flag an interpolated field aliased as first' do
    expect_no_offenses(<<~'RUBY', file)
      let(:fields) { "first: #{query_graphql_field(:credits_usage, args, [:credits_used])}" }
    RUBY
  end

  it 'does not flag a first: argument that is not a page size' do
    expect_no_offenses(<<~RUBY, file)
      let(:fields) { 'user { name(first: true) }' }
    RUBY
  end

  it 'flags a query that reads edges' do
    expect_offense(<<~RUBY, file)
      let(:fields) { 'edges { node { id } }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a spec that digs into nodes' do
    expect_offense(<<~RUBY, file)
      graphql_data_at(:project, :issues, :nodes)
                                         ^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a spec that digs into edges' do
    expect_offense(<<~RUBY, file)
      graphql_data_at(:project, :issues, :edges)
                                         ^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'flags a spec that builds the query with query_nodes' do
    expect_offense(<<~RUBY, file)
      let(:query) { query_nodes(:issues) }
                    ^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end

  it 'does not flag an empty file' do
    expect_no_offenses('', file)
  end

  it 'does not raise on a binary string' do
    expect_no_offenses(<<~'RUBY', file)
      let(:file_contents) { "\x00binary\xff".b }
    RUBY
  end

  it 'does not flag a query without a connection' do
    expect_no_offenses(<<~RUBY, file)
      let(:fields) { 'project { id name }' }
    RUBY
  end

  shared_examples 'counts queries' do |snippet|
    it "does not flag a spec that uses #{snippet}" do
      expect_no_offenses(<<~RUBY, file)
        let(:fields) { 'issues { nodes { id } }' }

        #{snippet}
      RUBY
    end
  end

  it_behaves_like 'counts queries', "it_behaves_like 'N+1 query check'"
  it_behaves_like 'counts queries', "include_examples 'N+1 query check', skip_cached: false"
  it_behaves_like 'counts queries', 'control = ActiveRecord::QueryRecorder.new { post_graphql(query) }'
  it_behaves_like 'counts queries', 'control = ::ActiveRecord::QueryRecorder.new { post_graphql(query) }'
  it_behaves_like 'counts queries', 'expect { post_graphql(query) }.not_to exceed_query_limit(control)'
  it_behaves_like 'counts queries', 'expect { post_graphql(query) }.not_to exceed_all_query_limit(control)'
  it_behaves_like 'counts queries', 'expect { post_graphql(query) }.to issue_same_number_of_queries_as(control)'
  it_behaves_like 'counts queries', 'expect { post_graphql(query) }.to match_query_count(control)'
  it_behaves_like 'counts queries', "it_should_behave_like 'N+1 query check'"
  it_behaves_like 'counts queries', 'expect_no_n_plus_one_queries'

  it 'does not flag a spec that only builds mutations with graphql_mutation' do
    expect_no_offenses(<<~RUBY, file)
      let(:mutation) { graphql_mutation(:bulk_update, input, 'users { nodes { id } }') }
    RUBY
  end

  it 'does not flag a spec that only sends mutations with post_graphql_mutation' do
    expect_no_offenses(<<~RUBY, file)
      let(:mutation) { 'mutation { bulkUpdate { users { nodes { id } } } }' }

      it { post_graphql_mutation(mutation, current_user: user) }
    RUBY
  end

  it 'flags a spec that sends a mutation and a list query' do
    expect_offense(<<~RUBY, file)
      let(:mutation) { graphql_mutation(:bulk_update, input) }
      let(:query) { 'issues { nodes { id } }' }
                    ^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]

      it { post_graphql(query, current_user: user) }
    RUBY
  end

  it 'flags a spec whose only shared example is not about N+1 queries' do
    expect_offense(<<~RUBY, file)
      it_behaves_like 'a working graphql query'

      let(:fields) { 'issues { nodes { id } }' }
                     ^^^^^^^^^^^^^^^^^^^^^^^^^ This spec queries a GraphQL list or connection but never counts queries. [...]
    RUBY
  end
end
