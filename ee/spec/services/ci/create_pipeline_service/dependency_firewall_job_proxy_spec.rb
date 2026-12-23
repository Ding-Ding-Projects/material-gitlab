# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::CreatePipelineService, feature_category: :dependency_firewall do # rubocop:disable RSpec/SpecFilePathFormat -- Per-feature specs for this service live in this directory
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :repository, group: group) }
  let_it_be(:user) { create(:user, developer_of: project) }

  let(:proxy_scripts) { { before_script: ['start proxy'], after_script: ['proxy summary'] } }
  let(:workflow) { {} }
  let(:config) { { **workflow, build: { script: 'make' }, test: { script: 'make test' } } }

  subject(:execute) { described_class.new(project, user, ref: 'master').execute(:push) }

  before do
    stub_ci_pipeline_yaml_file(Gitlab::Json.dump(config))
    allow_next_instance_of(::Gitlab::Security::Orchestration::ProjectDependencyFirewallJobProxy) do |proxy|
      allow(proxy).to receive(:scripts).and_return(proxy_scripts)
    end
    allow(::Gitlab::AppJsonLogger).to receive(:info).and_call_original
  end

  def proxy_log_lines
    have_received(:info).with(hash_including('event' => 'dependency_firewall_job_proxy_injected'))
  end

  it 'logs the job proxy once for the created pipeline, not once per job' do
    pipeline = execute.payload

    expect(pipeline).to be_persisted
    expect(pipeline.builds.map { |build| build.options[:before_script] }).to all(include('start proxy'))
    expect(::Gitlab::AppJsonLogger).to proxy_log_lines.once
    expect(::Gitlab::AppJsonLogger).to have_received(:info)
      .with(hash_including('gl_pipeline_id' => pipeline.id, 'gl_project_id' => project.id, 'job_count' => 2))
  end

  context 'with several jobs' do
    let(:config) { (1..6).to_h { |i| [:"job#{i}", { script: 'make' }] } }

    it 'counts the proxied jobs without querying the database' do
      recorders = []
      allow_next_instance_of(Gitlab::Ci::Pipeline::Chain::Metrics) do |step|
        allow(step).to receive(:dependency_firewall_job_proxy_job_count).and_wrap_original do |method, *args|
          count = nil
          recorders << ActiveRecord::QueryRecorder.new { count = method.call(*args) }
          count
        end
      end

      execute

      expect(recorders.map(&:count)).to eq([0])
      expect(::Gitlab::AppJsonLogger).to have_received(:info).with(hash_including('job_count' => 6))
    end
  end

  context 'when no job of the config can take the proxy' do
    let(:config) do
      { build: { script: 'make', tags: ['windows'] },
        test: { script: 'make test', image: 'mcr.microsoft.com/windows/servercore' } }
    end

    it 'logs nothing, although the scripts were built' do
      expect(execute.payload).to be_persisted
      expect(::Gitlab::AppJsonLogger).not_to proxy_log_lines
    end
  end

  context 'when only an inject_policy pipeline execution policy defines jobs' do
    let_it_be(:compliance_project) { create(:project, :empty_repo, group: group, developers: user) }
    let_it_be(:policies_project) { create(:project, :empty_repo, group: group) }

    before_all do
      create(:security_orchestration_policy_configuration, project: project,
        security_policy_management_project: policies_project)

      policy = build(:pipeline_execution_policy, pipeline_config_strategy: 'inject_policy',
        content: { include: [{ project: compliance_project.full_path, file: 'policy-ci.yml' }] })
      policies_project.repository.create_file(user, '.gitlab/security-policies/policy.yml',
        build(:orchestration_policy_yaml, pipeline_execution_policy: [policy]), message: 'Add policy',
        branch_name: policies_project.default_branch_or_main)
      compliance_project.repository.create_file(user, 'policy-ci.yml',
        { policy_job: { stage: 'test', script: 'x' } }.to_yaml, message: 'Add policy CI',
        branch_name: compliance_project.default_branch_or_main)
    end

    before do
      stub_licensed_features(security_orchestration_policies: true)
      stub_ci_pipeline_yaml_file(nil)
    end

    it 'logs nothing: the placeholder job that got the proxy is dropped, and policy jobs do not get it' do
      pipeline = execute.payload

      expect(pipeline).to be_persisted
      expect(pipeline.builds.map(&:name)).to contain_exactly('policy_job')
      expect(::Gitlab::AppJsonLogger).not_to proxy_log_lines
    end
  end

  context 'when recording fails' do
    before do
      allow(::Security::DependencyFirewall::Availability).to receive(:enforced_for?).and_raise(StandardError, 'boom')
    end

    it 'still creates the pipeline and tracks the error' do
      expect(::Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), project_id: project.id)

      expect(execute).to be_success
      expect(execute.payload).to be_persisted
    end
  end

  context 'when workflow:rules filter the pipeline out after the proxy is added to the config' do
    let(:workflow) { { workflow: { rules: [{ when: 'never' }] } } }

    it 'logs nothing, because no pipeline is created' do
      expect(execute.payload).not_to be_persisted
      expect(::Gitlab::AppJsonLogger).not_to proxy_log_lines
    end
  end

  context 'when the job proxy is not added' do
    let(:proxy_scripts) { nil }

    it 'logs nothing' do
      expect(execute.payload).to be_persisted
      expect(::Gitlab::AppJsonLogger).not_to proxy_log_lines
    end
  end
end
