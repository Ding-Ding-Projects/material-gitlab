# frozen_string_literal: true

# Requires `execute_query`, which sends the query with `post_graphql`. Define `add_records`, a lambda
# that creates more records the query returns, or the legacy `search_params` and `extra_iid_for_second_query`.
# `add_records` runs twice, so the query's page size (`first:`/`last:`) must fit all the records it creates.
module GraphqlNPlusOneQueryCheck
  include GitalyCallCounter

  def expect_no_n_plus_one_queries(threshold: 0, skip_cached: true, gitaly_threshold: 0)
    block_form = respond_to?(:add_records, true)
    unless block_form || respond_to?(:search_params, true)
      raise ArgumentError, 'Define `add_records`, or `search_params` and `extra_iid_for_second_query`'
    end

    add_records.call if block_form # with an empty list, preloads would run no queries in the control
    execute_query # "warm up" to prevent undeterministic counts
    expect(graphql_errors).to be_blank # Sanity check - ex falso quodlibet!

    control_gitaly_calls = 0
    control = ActiveRecord::QueryRecorder.new(skip_cached: skip_cached) do
      control_gitaly_calls = count_gitaly_calls { execute_query }
    end
    expect(control.count).to be > 0
    control_size = graphql_list_size(graphql_data) if block_form

    if block_form
      add_records.call
    else
      search_params[:iids] << extra_iid_for_second_query
    end

    gitaly_calls = 0
    expect { gitaly_calls = count_gitaly_calls { execute_query } }
      .not_to exceed_query_count_limit(control, skip_cached: skip_cached, threshold: threshold)
    expect(graphql_list_size(graphql_data)).to be > control_size if block_form
    expect(gitaly_calls).to be <= control_gitaly_calls + gitaly_threshold,
      "Expected a maximum of #{control_gitaly_calls + gitaly_threshold} Gitaly calls, got #{gitaly_calls}"
  end

  private

  def exceed_query_count_limit(control, skip_cached: true, threshold: 0)
    if skip_cached
      exceed_query_limit(control).with_threshold(threshold)
    else
      exceed_all_query_limit(control).with_threshold(threshold)
    end
  end

  # @note Counts the items in every list in the response, so it works whatever the query's shape.
  def graphql_list_size(data)
    case data
    when Array then data.size + data.sum { |item| graphql_list_size(item) }
    when Hash then data.each_value.sum { |value| graphql_list_size(value) }
    else 0
    end
  end
end

RSpec.shared_examples 'N+1 query check' do |threshold: 0, skip_cached: true, gitaly_threshold: 0|
  include GraphqlNPlusOneQueryCheck

  it 'prevents N+1 queries' do
    expect_no_n_plus_one_queries(threshold: threshold, skip_cached: skip_cached, gitaly_threshold: gitaly_threshold)
  end
end
