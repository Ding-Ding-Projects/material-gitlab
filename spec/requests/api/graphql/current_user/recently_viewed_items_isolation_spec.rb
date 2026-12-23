# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Recently viewed items in an Organization', :clean_gitlab_redis_shared_state,
  feature_category: :user_profile do
  include GraphqlHelpers

  let_it_be_with_reload(:current_organization) { create(:organization) }
  let_it_be(:current_user, freeze: false) { create(:user, organization: current_organization) }

  let_it_be(:project, freeze: false) do
    create(:project, group: create(:group, organization: current_organization),
      developers: current_user)
  end

  let_it_be(:other_project, freeze: false) do
    create(:project, group: create(:group, organization: create(:organization)),
      developers: current_user)
  end

  let_it_be(:work_item) { create(:work_item, project: project) }
  let_it_be(:other_work_item) { create(:work_item, project: other_project) }
  let_it_be(:merge_request) { create(:merge_request, :unique_branches, source_project: project) }
  let_it_be(:other_merge_request) { create(:merge_request, :unique_branches, source_project: other_project) }

  let(:query) do
    <<~GRAPHQL
      {
        currentUser {
          recentlyViewedItems {
            item {
              ... on WorkItem { id }
              ... on MergeRequest { id }
            }
          }
        }
      }
    GRAPHQL
  end

  before do
    [work_item, other_work_item].each do |item|
      Gitlab::Search::RecentWorkItems.new(user: current_user).log_view(item)
    end

    [merge_request, other_merge_request].each do |item|
      Gitlab::Search::RecentMergeRequests.new(user: current_user).log_view(item)
    end

    stub_current_data_context(organization: current_organization)
  end

  subject(:recently_viewed_ids) do
    post_graphql(query, current_user: current_user)

    graphql_data.dig('currentUser', 'recentlyViewedItems').pluck('item').compact.pluck('id')
  end

  context 'when the Organization is not isolated' do
    it 'returns items from every Organization' do
      expect(recently_viewed_ids).to contain_exactly(
        work_item.to_gid.to_s, other_work_item.to_gid.to_s,
        merge_request.to_gid.to_s, other_merge_request.to_gid.to_s
      )
    end
  end

  context 'when the Organization is isolated' do
    include_context 'with an isolated current organization'

    it 'returns only items from the Organization' do
      expect(recently_viewed_ids).to contain_exactly(work_item.to_gid.to_s, merge_request.to_gid.to_s)
    end

    context 'when a work item is authored by a banned user from another Organization' do
      let_it_be(:banned_author) { create(:user, :banned, organization: create(:organization)) }
      let_it_be(:hidden_work_item) { create(:work_item, project: project, author: banned_author) }

      before do
        Gitlab::Search::RecentWorkItems.new(user: current_user).log_view(hidden_work_item)
      end

      it 'does not return the hidden work item' do
        expect(recently_viewed_ids).to contain_exactly(work_item.to_gid.to_s, merge_request.to_gid.to_s)
      end
    end
  end
end
