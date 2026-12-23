# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Pipeline::Chain::Metrics, feature_category: :dependency_firewall do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user) }

  let(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', source: :push, user: user) }
  let(:stage) { create(:ci_stage, pipeline: pipeline) }
  let(:proxy_scripts) { { before_script: ['start proxy'], after_script: ['proxy summary'] } }
  let(:built_scripts) { proxy_scripts }
  let(:enforced) { true }
  let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

  let(:command) do
    Gitlab::Ci::Pipeline::Chain::Command.new(project: project, current_user: user, origin_ref: 'master')
  end

  subject(:run_chain) { described_class.new(pipeline, command).perform! }

  def create_job(before_script)
    create(:ci_build, pipeline: pipeline, ci_stage: stage, options: { before_script: before_script, script: ['x'] })
  end

  before do
    allow(::Gitlab::Metrics).to receive(:counter).and_call_original
    allow(::Gitlab::Metrics).to receive(:counter)
      .with(:gitlab_dependency_firewall_job_proxy_injections_total, anything).and_return(counter)
    allow(::Gitlab::AppJsonLogger).to receive(:info).and_call_original
    allow(command.pipeline_policy_context).to receive(:built_dependency_firewall_job_proxy_scripts)
      .and_return(built_scripts)
    allow(::Security::DependencyFirewall::Availability).to receive(:enforced_for?).with(project).and_return(enforced)
  end

  context 'when jobs of the created pipeline have the job proxy' do
    before do
      create_job(['start proxy', 'npm ci'])
      create_job(['start proxy'])
      create_job(['npm ci'])
      pipeline.reload
    end

    it 'logs the pipeline with the number of jobs that have the proxy, and counts it' do
      run_chain

      expect(::Gitlab::AppJsonLogger).to have_received(:info).with(
        'class_name' => described_class.name,
        'event' => 'dependency_firewall_job_proxy_injected',
        'gl_pipeline_id' => pipeline.id,
        'gl_project_id' => project.id,
        'gl_root_namespace_id' => group.id,
        'pipeline_source' => 'push',
        'ref' => 'master',
        'merge_request_id' => nil,
        'job_count' => 2,
        'enforced' => true
      ).once
      expect(counter).to have_received(:increment).with({ enforced: 'true' }).once
    end

    context 'when the firewall only monitors' do
      let(:enforced) { false }

      it 'records the injection as not enforced' do
        run_chain

        expect(::Gitlab::AppJsonLogger).to have_received(:info).with(hash_including('enforced' => false))
        expect(counter).to have_received(:increment).with({ enforced: 'false' })
      end
    end
  end

  context 'with a merge request pipeline' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }
    let(:pipeline) do
      create(:ci_pipeline, project: project, source: :merge_request_event, merge_request: merge_request,
        ref: merge_request.ref_path)
    end

    it 'records the merge request' do
      create_job(['start proxy'])
      pipeline.reload

      run_chain

      expect(::Gitlab::AppJsonLogger).to have_received(:info).with(hash_including(
        'pipeline_source' => 'merge_request_event', 'merge_request_id' => merge_request.id))
    end
  end

  shared_examples 'records nothing' do
    it 'records nothing' do
      run_chain

      expect(::Gitlab::AppJsonLogger).not_to have_received(:info)
        .with(hash_including('event' => 'dependency_firewall_job_proxy_injected'))
      expect(counter).not_to have_received(:increment)
    end
  end

  context 'when the scripts were built but no created job has them' do
    before do
      create_job(['npm ci'])
      create(:ci_bridge, pipeline: pipeline, ci_stage: stage)
      pipeline.reload
    end

    it_behaves_like 'records nothing'
  end

  context 'when the job proxy scripts were not built' do
    let(:built_scripts) { nil }

    before do
      create_job(['start proxy'])
      pipeline.reload
    end

    it_behaves_like 'records nothing'
  end
end
