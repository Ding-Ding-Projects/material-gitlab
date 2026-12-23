# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlowOptOut, feature_category: :ai_catalog_curation do
  let_it_be(:project) { create(:project) }
  let_it_be(:other_project) { create(:project) }
  let_it_be(:item) { create(:ai_catalog_item, :with_foundational_flow_reference) }
  let_it_be(:other_item) { create(:ai_catalog_item, :with_foundational_flow_reference) }

  describe 'associations' do
    it { is_expected.to belong_to(:project) }
    it { is_expected.to belong_to(:catalog_item).class_name('Ai::Catalog::Item') }
  end

  describe 'validations' do
    subject { create(:ai_catalog_foundational_flow_opt_out) }

    it { is_expected.to validate_uniqueness_of(:catalog_item_id).scoped_to(:project_id) }
  end

  describe 'scopes' do
    let_it_be(:opt_out) { create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: item) }
    let_it_be(:other_opt_out) do
      create(:ai_catalog_foundational_flow_opt_out, project: other_project, catalog_item: other_item)
    end

    it '.for_projects returns the opt-outs of the given projects' do
      expect(described_class.for_projects(project.id)).to contain_exactly(opt_out)
    end

    it '.for_catalog_items returns the opt-outs of the given items' do
      expect(described_class.for_catalog_items(other_item.id)).to contain_exactly(other_opt_out)
    end
  end

  describe '.opt_out!' do
    subject(:opt_out) { described_class.opt_out!(project_id: project.id, catalog_item_id: item.id) }

    it 'records the opt-out' do
      expect { opt_out }.to change { described_class.for_projects(project.id).pluck(:catalog_item_id) }
        .from([]).to([item.id])
    end

    it 'keeps the existing opt-out when called twice', :freeze_time do
      existing = create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: item,
        created_at: 1.day.ago)

      expect { opt_out }.not_to change { described_class.count }
      expect(existing.reload.created_at).to eq(1.day.ago)
    end
  end

  describe '.opt_in!' do
    let_it_be(:opt_out) { create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: item) }
    let_it_be(:kept) { create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: other_item) }
    let_it_be(:kept_elsewhere) do
      create(:ai_catalog_foundational_flow_opt_out, project: other_project, catalog_item: item)
    end

    it 'deletes only the opt-out of the given project and item' do
      described_class.opt_in!(project_id: project.id, catalog_item_id: item.id)

      expect(described_class.all).to contain_exactly(kept, kept_elsewhere)
    end
  end

  describe '.catalog_item_ids_for_project' do
    before_all do
      create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: item)
      create(:ai_catalog_foundational_flow_opt_out, project: other_project, catalog_item: other_item)
    end

    it 'returns the opted-out item ids of the project' do
      expect(described_class.catalog_item_ids_for_project(project.id)).to contain_exactly(item.id)
    end
  end

  describe '.project_catalog_item_pairs' do
    before_all do
      create(:ai_catalog_foundational_flow_opt_out, project: project, catalog_item: item)
      create(:ai_catalog_foundational_flow_opt_out, project: other_project, catalog_item: other_item)
      create(:ai_catalog_foundational_flow_opt_out, catalog_item: item)
    end

    it 'returns the opted-out [project_id, catalog_item_id] pairs of the given projects' do
      expect(described_class.project_catalog_item_pairs([project.id, other_project.id]))
        .to contain_exactly([project.id, item.id], [other_project.id, other_item.id])
    end
  end
end
