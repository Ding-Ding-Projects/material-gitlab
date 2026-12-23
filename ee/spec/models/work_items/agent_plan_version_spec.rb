# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::AgentPlanVersion, feature_category: :team_planning do
  let_it_be(:agent_plan) { create(:work_item_agent_plan) }

  describe 'associations' do
    it { is_expected.to belong_to(:agent_plan).class_name('WorkItems::AgentPlan') }
    it { is_expected.to belong_to(:namespace) }
    it { is_expected.to belong_to(:author).class_name('User').optional }
    it { is_expected.to belong_to(:workflow).class_name('Ai::DuoWorkflows::Workflow').optional }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:content) }
    it { is_expected.to validate_length_of(:content).is_at_most(WorkItems::AgentPlan::CONTENT_LENGTH_MAX) }
  end

  describe 'sharding key' do
    subject { described_class.new(agent_plan: agent_plan) }

    it { is_expected.to populate_sharding_key(:namespace_id).with(agent_plan.namespace_id) }
  end

  it 'does not load the namespace when it creates a version' do
    agent_plan

    queries = ActiveRecord::QueryRecorder.new { described_class.create!(agent_plan: agent_plan, content: '**Plan**') }

    expect(queries.log.grep(/namespaces/)).to be_empty
  end

  it 'stores only the content in object storage', :aggregate_failures do
    version = described_class.create!(agent_plan: agent_plan, content: '**Plan**')
    reloaded = described_class.find(version.id)

    expect(reloaded.content).to eq('**Plan**')
    expect(Gitlab::Json.safe_parse(reloaded.content_file.read)).to eq('content' => '**Plan**')
    expect(reloaded.content_file.path).to include("/versions/#{version.id}/")
  end

  context 'with loose foreign key on users.author_id' do
    it_behaves_like 'cleanup by a loose foreign key' do
      let_it_be(:parent) { create(:user) }
      let_it_be(:model) { create(:work_item_agent_plan_version, author_id: parent.id) }
    end
  end

  describe 'foreign keys' do
    let_it_be(:project) { create(:project) }

    def create_plan
      create(:work_item_agent_plan, work_item: create(:work_item, project: project))
    end

    it 'deletes only the versions of a destroyed plan', :aggregate_failures do
      plan = create_plan
      other_plan = create_plan
      create_list(:work_item_agent_plan_version, 2, agent_plan: plan)
      kept = create(:work_item_agent_plan_version, agent_plan: other_plan)

      plan.destroy!

      expect(described_class.where(work_item_id: plan.work_item_id)).to be_empty
      expect(described_class.all).to contain_exactly(kept)
    end

    it 'clears the workflow of a version when the workflow is deleted' do
      workflow = create(:duo_workflows_workflow, project: project)
      version = create(:work_item_agent_plan_version, workflow_id: workflow.id)

      Ai::DuoWorkflows::Workflow.id_in(workflow.id).delete_all

      expect(version.reload.workflow_id).to be_nil
    end

    it 'clears the current version of a plan when that version is deleted' do
      plan = create_plan
      version = create(:work_item_agent_plan_version, agent_plan: plan)
      plan.update_column(:current_version_id, version.id)

      described_class.id_in(version.id).delete_all

      expect(plan.reload.current_version_id).to be_nil
      expect(plan.work_item_id).to be_present
    end

    it 'does not accept the version of another plan as the current version' do
      plan = create_plan
      other_version = create(:work_item_agent_plan_version, agent_plan: create_plan)

      expect { plan.update_column(:current_version_id, other_version.id) }
        .to raise_error(ActiveRecord::InvalidForeignKey)
    end
  end
end
