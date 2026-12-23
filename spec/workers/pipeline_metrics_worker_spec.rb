# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PipelineMetricsWorker, feature_category: :continuous_integration do
  let_it_be(:project) { create(:project, :small_repo) }

  let!(:merge_request) do
    create(
      :merge_request, :skip_diff_creation,
      source_project: project, source_branch: pipeline.ref, head_pipeline: pipeline
    )
  end

  let(:pipeline) do
    create(
      :ci_pipeline,
      status: status,
      project: project,
      ref: 'master',
      sha: project.repository.commit('master').id,
      started_at: 1.hour.ago,
      finished_at: Time.current
    )
  end

  let(:status) { 'pending' }

  describe '#perform' do
    subject(:perform) { described_class.new.perform(pipeline.id) }

    context 'when pipeline is running' do
      let(:status) { 'running' }

      it 'updates metrics without a separate merge request lookup' do
        expect { perform }.to make_queries_matching(/FROM "merge_requests"|UPDATE "merge_request_metrics"/, 1)
      end

      it 'leaves metrics unchanged if the pipeline is no longer the head' do
        merge_request.update!(head_pipeline: nil)

        expect { perform }.not_to change { merge_request.metrics.reload.attributes }
      end

      it 'records the build start time' do
        perform

        expect(merge_request.reload.metrics.latest_build_started_at).to be_like_time(pipeline.started_at)
      end

      it 'clears the build end time' do
        perform

        expect(merge_request.reload.metrics.latest_build_finished_at).to be_nil
      end

      it 'records the pipeline' do
        perform

        expect(merge_request.reload.metrics.pipeline).to eq(pipeline)
      end
    end

    context 'when pipeline succeeded' do
      let(:status) { 'success' }

      it 'records the build end time' do
        perform

        expect(merge_request.reload.metrics.latest_build_finished_at).to be_like_time(pipeline.finished_at)
      end

      it 'records the pipeline' do
        perform

        expect(merge_request.reload.metrics.pipeline).to eq(pipeline)
      end
    end
  end
end
