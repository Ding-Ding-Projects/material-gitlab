# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::SoftwareFactory::Run, feature_category: :value_stream_management do
  let_it_be(:project) { create(:project) }

  describe 'associations' do
    it { is_expected.to belong_to(:project).required }
    it { is_expected.to belong_to(:user).optional }
    it { is_expected.to belong_to(:item_version).class_name('Ai::Catalog::ItemVersion').optional }
  end

  describe 'attribution' do
    it 'stores its user, item version and factory definition version', :aggregate_failures do
      run = create(:ai_software_factory_run, :with_attribution, project: project)
      user = run.user
      item_version = run.item_version

      run.reload

      expect(run.user).to eq(user)
      expect(run.item_version).to eq(item_version)
      expect(run.factory_definition_version).to eq(1)
    end

    it 'can be stored without attribution' do
      expect(build(:ai_software_factory_run, project: project)).to be_valid
    end
  end

  describe 'readonly attributes' do
    it 'does not change attributes set at creation' do
      run = create(:ai_software_factory_run, :with_attribution, project: project)
      original = run.attributes.slice('project_id', 'user_id', 'ai_catalog_item_version_id',
        'factory_definition_version')

      run.update!(
        project: create(:project),
        user: create(:user),
        item_version: create(:ai_catalog_software_factory_version),
        factory_definition_version: 2
      )

      expect(run.reload.attributes.slice(*original.keys)).to eq(original)
    end
  end

  describe 'foreign keys' do
    let(:run) { create(:ai_software_factory_run, :with_attribution, project: project) }

    it 'nullifies user_id when the user is deleted' do
      run.user.destroy!

      expect(run.reload.user_id).to be_nil
    end

    it 'nullifies ai_catalog_item_version_id when the item version is deleted' do
      run.item_version.item.update_columns(latest_version_id: nil, latest_released_version_id: nil)
      run.item_version.delete

      expect(run.reload.ai_catalog_item_version_id).to be_nil
    end

    it 'deletes the run when the project is deleted' do
      other_project = create(:project)
      other_run = create(:ai_software_factory_run, project: other_project)

      other_project.delete

      expect(other_run).not_to exist_in_database
    end
  end
end
