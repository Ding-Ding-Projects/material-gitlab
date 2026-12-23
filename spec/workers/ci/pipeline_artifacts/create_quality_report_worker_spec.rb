# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Ci::PipelineArtifacts::CreateQualityReportWorker, feature_category: :code_quality do
  describe '#perform' do
    subject(:perform) { described_class.new.perform(pipeline_id) }

    let(:pipeline_id) { non_existing_record_id }

    it 'does not look up the pipeline' do
      expect(Ci::Pipeline).not_to receive(:find_by_id)

      perform
    end

    it 'does not run any queries' do
      expect { perform }.not_to exceed_query_limit(0)
    end

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { pipeline_id }
    end
  end
end
