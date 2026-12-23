# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeTrains::CancelPipelineWorker, feature_category: :merge_trains do
  let_it_be(:project) { create(:project) }
  let_it_be(:new_pipeline) { create(:ci_pipeline, :running, project: project) }

  let(:pipeline) { create(:ci_pipeline, :running, project: project) }
  let!(:job) { create(:ci_build, :running, pipeline: pipeline) }

  describe '#perform' do
    it 'cancels the pipeline and attributes the cancellation', :aggregate_failures do
      described_class.new.perform(pipeline.id, new_pipeline.id)

      expect(job.reset.status).to eq('canceled')
      expect(pipeline.reset.auto_canceled_by_id).to eq(new_pipeline.id)
    end

    it 'cancels the pipeline without attribution' do
      described_class.new.perform(pipeline.id)

      expect(job.reset.status).to eq('canceled')
    end

    context 'when the pipeline has finished but a child pipeline is still running' do
      let(:pipeline) { create(:ci_pipeline, :success, project: project) }
      let!(:job) { create(:ci_build, :success, pipeline: pipeline) }
      let(:child_pipeline) { create(:ci_pipeline, :running, child_of: pipeline) }
      let!(:child_job) { create(:ci_build, :running, :interruptible, pipeline: child_pipeline) }

      it 'cancels the child pipeline', :aggregate_failures do
        described_class.new.perform(pipeline.id, new_pipeline.id)

        expect(child_job.reset.status).to eq('canceled')
        expect(child_pipeline.reset.auto_canceled_by_id).to eq(new_pipeline.id)
        expect(job.reset.status).to eq('success')
      end

      context 'when the child pipeline can still trigger pipelines' do
        let!(:bridge) { create(:ci_bridge, :running, pipeline: child_pipeline) }

        it 'cancels the trigger jobs before it lists the child pipelines' do
          allow_next_found_instance_of(Ci::Pipeline) do |found_pipeline|
            allow(found_pipeline).to receive(:all_child_pipelines).and_wrap_original do |original|
              expect(bridge.reset.status).to eq('canceled')

              original.call
            end
          end

          described_class.new.perform(pipeline.id, new_pipeline.id)

          expect(child_job.reset.status).to eq('canceled')
        end
      end
    end

    it 'does nothing when the pipeline no longer exists' do
      expect(Ci::CancelPipelineService).not_to receive(:new)

      described_class.new.perform(non_existing_record_id)
    end

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [pipeline.id, new_pipeline.id] }

      it 'cancels the pipeline' do
        perform_idempotent_work

        expect(job.reset.status).to eq('canceled')
      end
    end
  end
end
