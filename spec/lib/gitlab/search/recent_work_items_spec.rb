# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Gitlab::Search::RecentWorkItems, feature_category: :global_search do
  let(:parent_type) { :project }

  def create_item(content:, parent:)
    create(:work_item, title: content, project: parent)
  end

  it_behaves_like 'search recent items'

  describe 'organization filtering', :clean_gitlab_redis_shared_state do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:user) { create(:user, organization: organization) }
    let_it_be(:project) { create(:project, :public, organization: organization) }
    let_it_be(:other_project) { create(:project, :public, organization: other_organization) }
    let_it_be(:group) { create(:group, :public, organization: organization) }
    let_it_be(:other_group) { create(:group, :public, organization: other_organization) }
    let_it_be(:project_item) { create(:work_item, title: 'work item', project: project) }
    let_it_be(:other_project_item) { create(:work_item, title: 'work item', project: other_project) }
    let_it_be(:group_item) { create(:work_item, :group_level, title: 'work item', namespace: group) }
    let_it_be(:other_group_item) { create(:work_item, :group_level, title: 'work item', namespace: other_group) }

    subject(:recent_items) { described_class.new(user: user, **kwargs) }

    before do
      # Group-level work items need a license to be readable, which is not what this block covers
      [group_item, other_group_item].each { |item| stub_ability(user, item, read_work_item: true) }

      [project_item, other_project_item, group_item, other_group_item].each do |item|
        described_class.new(user: user).log_view(item)
      end
    end

    context 'when organization_id is given' do
      let(:kwargs) { { organization_id: organization.id } }

      it 'returns only work items from the organization', :aggregate_failures do
        expect(recent_items.search('work')).to contain_exactly(project_item, group_item)
        expect(recent_items.latest_with_timestamps.keys).to contain_exactly(project_item, group_item)
      end

      context 'when more recent views of other organizations fill the limit' do
        before do
          create_list(:work_item, Gitlab::Search::RecentItems::SEARCH_LIMIT, title: 'work item',
            project: other_project).each do |item|
            described_class.new(user: user).log_view(item)
          end
        end

        it 'still returns work items from the organization', :aggregate_failures do
          expect(recent_items.search('work')).to contain_exactly(project_item, group_item)
          expect(recent_items.latest_with_timestamps.keys).to contain_exactly(project_item, group_item)
        end
      end
    end

    context 'when organization_id is not given' do
      let(:kwargs) { {} }

      it 'returns work items from all organizations', :aggregate_failures do
        all_items = [project_item, other_project_item, group_item, other_group_item]

        expect(recent_items.search('work')).to match_array(all_items)
        expect(recent_items.latest_with_timestamps.keys).to match_array(all_items)
      end
    end
  end
end
