# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Milestones through NamespaceQuery', feature_category: :team_planning do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:parent_group) { create(:group, :private, developers: current_user) }
  let_it_be(:group) { create(:group, :private, parent: parent_group) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:ancestor_milestone) do
    create(:milestone, :closed, group: parent_group, title: 'Sprint 1', due_date: 3.days.from_now.to_date)
  end

  let_it_be(:group_milestone) do
    create(:milestone, :closed, group: group, title: 'Sprint 2', due_date: 2.days.from_now.to_date)
  end

  let_it_be(:project_milestone) do
    create(:milestone, :closed, project: project, title: 'Sprint 3', due_date: 1.day.from_now.to_date)
  end

  let_it_be(:active_milestone) { create(:milestone, group: group, title: 'Sprint 4') }
  let_it_be(:non_matching_milestone) { create(:milestone, :closed, group: group, title: 'Backlog') }

  shared_examples 'namespace milestone parity' do
    let(:filters) { { include_ancestors: true, search_title: 'Sprint', state: :closed } }
    let(:selection) do
      query_graphql_field(:milestones, filters.merge(sort: :DUE_DATE_DESC),
        'nodes { id title state subgroupMilestone }')
    end

    it 'returns the same filtered and sorted milestones as the resource field' do
      query = wrap_query([:namespace, root_field].map do |field|
        query_graphql_field(field, { full_path: resource.full_path }, selection)
      end.join(' '))

      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:namespace, :milestones)).to eq(graphql_data_at(root_field, :milestones))
      expect(graphql_data_at(:namespace, :milestones, :nodes).pluck('id')).to eq(all_records)
    end

    it 'does not increase the query count as more milestones are returned', :use_sql_query_cache do
      query = graphql_query_for(:namespace, { full_path: resource.full_path }, selection)
      post_graphql(query, current_user: current_user)

      control = ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: current_user) }
      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:namespace, :milestones, :nodes).pluck('id')).to eq(all_records)

      extra_milestone = create(:milestone, :closed, group: group, title: 'Sprint 5')

      expect { post_graphql(query, current_user: current_user) }.not_to exceed_all_query_limit(control)
      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:namespace, :milestones, :nodes).pluck('id'))
        .to match_array(all_records + [extra_milestone.to_global_id.to_s])
    end

    it 'does not expose milestones to a user without access' do
      post_graphql(milestones_query(resource.full_path), current_user: create(:user))

      expect_graphql_errors_to_be_empty
      expect(graphql_data).to include('namespace' => nil)
    end

    describe 'sorting and pagination' do
      let(:data_path) { [:namespace, :milestones] }
      let(:first_param) { 1 }
      let(:sort_param) { :DUE_DATE_DESC }

      def pagination_query(arguments)
        milestones_query(resource.full_path, filters.merge(arguments.to_h))
      end

      it_behaves_like 'sorted paginated query'
    end
  end

  context 'for a group path' do
    let(:resource) { group }
    let(:root_field) { :group }
    let(:all_records) { [ancestor_milestone, group_milestone].map(&:to_global_id).map(&:to_s) }

    it_behaves_like 'namespace milestone parity'
  end

  context 'for a project path' do
    let(:resource) { project }
    let(:root_field) { :project }
    let(:all_records) { [ancestor_milestone, group_milestone, project_milestone].map(&:to_global_id).map(&:to_s) }

    it_behaves_like 'namespace milestone parity'
  end

  it 'returns null milestones for a readable project namespace with milestones disabled' do
    public_project = create(:project, :public, :issues_disabled, :merge_requests_disabled)

    post_graphql(milestones_query(public_project.full_path), current_user: current_user)

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:namespace)).to include('milestones' => nil)
  end

  it 'returns null milestones without errors for a user namespace' do
    user_with_namespace = create(:user, :with_namespace)

    post_graphql(milestones_query(user_with_namespace.namespace.full_path), current_user: user_with_namespace)

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:namespace)).to include('milestones' => nil)
  end

  def milestones_query(path, args = {})
    graphql_query_for(:namespace, { full_path: path }, query_graphql_field(:milestones, args,
      'nodes { id title } pageInfo { startCursor endCursor }'))
  end
end
