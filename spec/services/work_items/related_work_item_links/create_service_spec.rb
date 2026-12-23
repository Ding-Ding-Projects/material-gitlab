# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::RelatedWorkItemLinks::CreateService, feature_category: :portfolio_management do
  describe '#execute' do
    let_it_be(:user) { create(:user) }
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, group: group) }
    let_it_be(:issuable) { create(:work_item, project: project) }
    let_it_be(:issuable2) { create(:work_item, project: project) }
    let_it_be(:restricted_issuable) { create(:work_item) }
    let_it_be(:public_project) { create(:project, :public) }
    let_it_be(:readonly_issuable) { create(:work_item, project: public_project) }
    let_it_be(:another_project) { create(:project, group: group) }
    let_it_be(:issuable3) { create(:work_item, project: another_project) }
    let_it_be(:issuable_a) { create(:work_item, project: project) }
    let_it_be(:issuable_b) { create(:work_item, project: project) }
    let_it_be(:issuable_link) { create(:work_item_link, source: issuable, target: issuable_b) }

    let(:issuable_parent) { issuable.project }
    let(:issuable_type) { 'work item' }
    let(:issuable_link_class) { WorkItems::RelatedWorkItemLink }
    let(:params) { {} }

    before_all do
      project.add_guest(user)
      another_project.add_guest(user)
    end

    it_behaves_like 'issuable link creation', use_references: false do
      let(:response_keys) { [:status, :created_references, :message] }
      let(:async_notes) { true }
      let(:already_assigned_error_msg) { "Items are already linked" }
      let(:no_found_error_msg) do
        'No matching work item found. Make sure you are adding a valid ID and you have access to the item.'
      end
    end

    context 'when a project is being deleted' do
      let_it_be(:deleting_project) { create(:project, group: group, pending_delete: true) }
      let_it_be(:work_item_in_deleting_project) { create(:work_item, project: deleting_project) }

      before_all do
        deleting_project.add_guest(user)
      end

      it 'does not link from a work item in that project', :aggregate_failures do
        result = described_class.new(work_item_in_deleting_project, user, { target_issuable: [issuable2] }).execute

        expect(result).to include(status: :error, http_status: 404)
        expect(WorkItems::RelatedWorkItemLink.where(source: work_item_in_deleting_project)).to be_empty
      end

      it 'does not link to a work item in that project', :aggregate_failures do
        result = described_class.new(issuable2, user, { target_issuable: [work_item_in_deleting_project] }).execute

        expect(result[:status]).to eq(:error)
        expect(WorkItems::RelatedWorkItemLink.where(target: work_item_in_deleting_project)).to be_empty
      end
    end
  end
end
