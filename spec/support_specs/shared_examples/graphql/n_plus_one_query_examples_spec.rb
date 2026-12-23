# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "'N+1 query check' shared example", type: :request, feature_category: :api do
  include GraphqlHelpers
  include GraphqlNPlusOneQueryCheck

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :public) }

  def expect_check_to_fail_with(message)
    expect { expect_no_n_plus_one_queries }.to raise_error(RSpec::Expectations::ExpectationNotMetError, message)
  end

  context 'with add_records' do
    let(:add_records) { -> { create(:label, project: project) } }

    # @note Calls Gitaly the first time each label is authorized, so each new label adds exactly one call.
    def stub_gitaly_call_per_label
      repository = project.repository.raw_repository
      seen_label_ids = Set.new
      allow(Types::LabelType).to receive(:authorized?).and_wrap_original do |original, object, *args, **kwargs|
        repository.exists? if seen_label_ids.add?(object.id)
        original.call(object, *args, **kwargs)
      end
    end

    def execute_query
      post_graphql(graphql_query_for(:project, { full_path: project.full_path }, query_nodes(:labels, :title)),
        current_user: user)
    end

    it_behaves_like 'N+1 query check'

    it 'fails when each record runs its own query' do
      allow(Types::LabelType).to receive(:authorized?).and_wrap_original do |original, object, *args, **kwargs|
        Label.where(id: object.id).exists?
        original.call(object, *args, **kwargs)
      end

      expect_check_to_fail_with(/Expected a maximum of \d+ queries, got \d+/)
    end

    it 'fails when each record makes its own Gitaly call' do
      stub_gitaly_call_per_label

      expect_check_to_fail_with(/Expected a maximum of \d+ Gitaly calls, got \d+/)
    end

    it 'allows extra Gitaly calls up to gitaly_threshold' do
      stub_gitaly_call_per_label

      expect_no_n_plus_one_queries(gitaly_threshold: 1)
    end

    context 'when add_records creates records the query does not return' do
      let(:add_records) { -> { create(:label) } }

      it 'fails' do
        expect_check_to_fail_with(/expected: > \d+/)
      end
    end
  end

  context 'with search_params and extra_iid_for_second_query' do
    let_it_be(:issues) { create_list(:issue, 2, project: project) }

    let(:search_params) { { iids: [issues.first.iid.to_s] } }
    let(:extra_iid_for_second_query) { issues.last.iid.to_s }

    def execute_query
      issues_field = query_graphql_field(:issues, search_params, query_graphql_field(:nodes, nil, [:title]))
      post_graphql(graphql_query_for(:project, { full_path: project.full_path }, issues_field), current_user: user)
    end

    it_behaves_like 'N+1 query check'

    it 'fails when each record runs its own query' do
      allow(Types::IssueType).to receive(:authorized?).and_wrap_original do |original, object, *args, **kwargs|
        Issue.where(id: object.id).exists?
        original.call(object, *args, **kwargs)
      end

      expect_check_to_fail_with(/Expected a maximum of \d+ queries, got \d+/)
    end
  end

  context 'without add_records or search_params' do
    it 'raises an error that names both forms' do
      expect { expect_no_n_plus_one_queries }.to raise_error(ArgumentError, /`add_records`, or `search_params`/)
    end
  end
end
