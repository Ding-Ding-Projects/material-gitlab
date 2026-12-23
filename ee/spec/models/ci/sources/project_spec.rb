# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Sources::Project, feature_category: :continuous_integration do
  describe 'Relations' do
    it 'belongs to a pipeline through composite keys, as the inverse of its source_project' do
      is_expected.to belong_to(:pipeline).required.class_name('Ci::Pipeline').inverse_of(:source_project)
        .with_query_constraints([:pipeline_id, :partition_id]).with_primary_key([:id, :partition_id])
    end

    it { is_expected.to belong_to(:source_project).required.class_name('::Project') }
  end

  describe 'Validations' do
    let!(:project_source) { create(:ci_sources_project) }

    it { is_expected.to validate_uniqueness_of(:pipeline_id).scoped_to(:source_project_id) }
  end

  context 'with loose foreign key on ci_sources_projects.source_project_id' do
    it_behaves_like 'cleanup by a loose foreign key' do
      let!(:parent) { create(:project) }
      let!(:model) { create(:ci_sources_project, source_project: parent) }
    end
  end
end
