# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Gitlab::Search::RecentMergeRequests, feature_category: :code_review_workflow do
  let(:parent_type) { :project }

  def create_item(content:, parent:)
    create(:merge_request, :unique_branches, title: content, target_project: parent, source_project: parent)
  end

  it_behaves_like 'search recent items'

  describe 'organization filtering', :clean_gitlab_redis_shared_state do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:user) { create(:user, organization: organization) }
    let_it_be(:project) { create(:project, :public, organization: organization) }
    let_it_be(:other_project) { create(:project, :public, organization: other_organization) }
    let_it_be(:merge_request) do
      create(:merge_request, :unique_branches, title: 'merge request', source_project: project)
    end

    let_it_be(:other_merge_request) do
      create(:merge_request, :unique_branches, title: 'merge request', source_project: other_project)
    end

    subject(:recent_items) { described_class.new(user: user, **kwargs) }

    before do
      [merge_request, other_merge_request].each do |item|
        described_class.new(user: user).log_view(item)
      end
    end

    context 'when organization_id is given' do
      let(:kwargs) { { organization_id: organization.id } }

      it 'returns only merge requests from the organization', :aggregate_failures do
        expect(recent_items.search('merge')).to contain_exactly(merge_request)
        expect(recent_items.latest_with_timestamps.keys).to contain_exactly(merge_request)
      end

      context 'when more recent views of other organizations fill the limit' do
        before do
          create_list(:merge_request, Gitlab::Search::RecentItems::SEARCH_LIMIT, :unique_branches,
            title: 'merge request', source_project: other_project).each do |item|
            described_class.new(user: user).log_view(item)
          end
        end

        it 'still returns merge requests from the organization', :aggregate_failures do
          expect(recent_items.search('merge')).to contain_exactly(merge_request)
          expect(recent_items.latest_with_timestamps.keys).to contain_exactly(merge_request)
        end
      end
    end

    context 'when organization_id is not given' do
      let(:kwargs) { {} }

      it 'returns merge requests from all organizations', :aggregate_failures do
        expect(recent_items.search('merge')).to contain_exactly(merge_request, other_merge_request)
        expect(recent_items.latest_with_timestamps.keys).to contain_exactly(merge_request, other_merge_request)
      end
    end
  end
end
