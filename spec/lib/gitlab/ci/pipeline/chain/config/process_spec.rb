# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Pipeline::Chain::Config::Process, feature_category: :pipeline_composition do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { project.first_owner }

  let(:pipeline) { build(:ci_pipeline, project: project, ref: 'master') }
  let(:command) do
    Gitlab::Ci::Pipeline::Chain::Command.new(
      project: project,
      current_user: user,
      origin_ref: 'master',
      save_incompleted: true
    )
  end

  let(:step) { described_class.new(pipeline, command) }

  before do
    stub_ci_pipeline_yaml_file(ci_yaml)
    Gitlab::Ci::Pipeline::Chain::Config::Content.new(pipeline, command).perform!
  end

  describe '#perform!' do
    subject(:perform) { step.perform! }

    context 'when config is valid' do
      let(:ci_yaml) { YAML.dump(test_job: { stage: 'test', script: 'echo test' }) }

      it 'sets yaml_processor_result on command', :aggregate_failures do
        perform

        expect(command.yaml_processor_result).to be_present
        expect(command.yaml_processor_result).to be_valid
        expect(step.break?).to be false
      end
    end

    context 'when all includes are filtered out leaving no visible jobs' do
      let(:ci_yaml) do
        <<~YAML
          include:
            - local: .filtered.yml
              rules:
                - if: $CI_PIPELINE_SOURCE == "merge_request_event"
        YAML
      end

      it 'reports filtered_by_rules instead of config_error', :aggregate_failures do
        perform

        expect(pipeline.failure_reason).to eq('filtered_by_rules')
        expect(pipeline.errors.full_messages).to include(a_string_including('would have been empty'))
      end
    end

    context 'when config genuinely has no jobs and no includes' do
      let(:ci_yaml) { YAML.dump(stages: ['test']) }

      it 'reports config_error', :aggregate_failures do
        perform

        expect(pipeline.failure_reason).to eq('config_error')
        expect(pipeline.errors.full_messages).to include(a_string_including('at least one visible job'))
      end
    end

    context 'when config has a syntax error' do
      let(:ci_yaml) { 'invalid: yaml: content: [' }

      it 'reports config_error and keeps the invalid result on the command', :aggregate_failures do
        perform

        expect(step.break?).to be true
        expect(pipeline.failure_reason).to eq('config_error')
        expect(command.yaml_processor_result).to be_present
        expect(command.yaml_processor_result).not_to be_valid
      end
    end

    context 'when loading the config raises an error' do
      let(:ci_yaml) { YAML.dump(test_job: { stage: 'test', script: 'echo test' }) }
      let(:correlation_id) { 'abc123' }

      before do
        allow(Labkit::Correlation::CorrelationId).to receive(:current_id).and_return(correlation_id)
        allow_next_instance_of(Gitlab::Ci::YamlProcessor) do |processor|
          allow(processor).to receive(:execute).and_raise(error)
        end
      end

      where(:error) do
        [
          GRPC::Unavailable.new('unavailable'),
          Gitlab::Git::CommandError.new(GRPC::Unavailable.new('unavailable'))
        ]
      end

      with_them do
        it 'reports a transient Gitaly error as gitaly_unavailable without persisting the pipeline',
          :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(error, project_id: project.id, sha: pipeline.sha)

          perform

          expect(step.break?).to be true
          expect(pipeline.failure_reason).to eq('gitaly_unavailable')
          expect(pipeline).not_to be_persisted
          expect(pipeline.errors.full_messages).to include(
            a_string_including('Could not read the CI/CD configuration', correlation_id)
          )
        end
      end

      context 'when the error is not a transient Gitaly error' do
        let(:error) { Gitlab::Git::CommandError.new(GRPC::Internal.new('internal')) }

        it 'reports an undefined config error and persists the pipeline', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(error, project_id: project.id, sha: pipeline.sha)

          perform

          expect(pipeline.failure_reason).to eq('config_error')
          expect(pipeline).to be_persisted
          expect(pipeline.errors.full_messages).to include("Undefined error (#{correlation_id})")
        end
      end
    end
  end
end
