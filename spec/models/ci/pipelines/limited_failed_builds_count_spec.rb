# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Pipelines::LimitedFailedBuildsCount, feature_category: :continuous_integration do
  let_it_be(:pipeline) { create(:ci_pipeline) }
  let_it_be(:other_pipeline) { create(:ci_pipeline) }

  before_all do
    create_list(:ci_build, 3, :failed, :without_job_definition, pipeline: pipeline)
    create(:ci_build, :failed, :without_job_definition, pipeline: other_pipeline)
    create(:ci_build, :failed, :retried, :without_job_definition, pipeline: other_pipeline)
    create(:ci_build, :success, :without_job_definition, pipeline: other_pipeline)
    create(:ci_bridge, :failed, pipeline: other_pipeline)
  end

  before do
    stub_const('Ci::Pipeline::COUNT_FAILED_JOBS_LIMIT', 2)
  end

  describe '#value' do
    it 'counts the latest failed builds of each pipeline up to the limit, in one batch' do
      counts = [pipeline, other_pipeline].map { |pipeline| described_class.new(pipeline).value }.map(&:to_i)

      expect(counts).to eq([2, 1])
    end
  end
end
