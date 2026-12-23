# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::HierarchyPage, feature_category: :duo_agent_platform do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subgroup_project) { create(:project, group: subgroup) }
  let_it_be(:other_project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: [project, subgroup_project, other_project]) }

  let_it_be(:running_workflow) do
    create(:duo_workflows_workflow, :running, project: project, user: user, created_at: 4.days.ago)
  end

  let_it_be(:finished_workflow) do
    create(:duo_workflows_workflow, :finished, project: project, user: user, created_at: 3.days.ago)
  end

  let_it_be(:subgroup_project_workflow) do
    create(:duo_workflows_workflow, :input_required, project: subgroup_project, user: user, created_at: 2.days.ago)
  end

  let_it_be(:group_workflow) do
    create(:duo_workflows_workflow, :running, namespace: group, user: user, created_at: 1.day.ago)
  end

  let_it_be(:other_project_workflow) do
    create(:duo_workflows_workflow, project: other_project, user: user, created_at: 5.days.ago)
  end

  let(:scope) { Ai::DuoWorkflows::Workflow.order_by_with_id_tie_breaker('created_desc', :desc) }
  let(:project_ids) { Project.id_in([project.id, subgroup_project.id]).select(:id) }
  let(:namespace_ids) { Namespace.id_in([group.id, subgroup.id]).select(:id) }
  let(:limit) { 20 }
  let(:statuses) { nil }

  subject(:results) do
    described_class.new(
      scope: scope, project_ids: project_ids, namespace_ids: namespace_ids, limit: limit, statuses: statuses
    ).execute
  end

  it 'returns the sessions of the projects and namespaces, newest first' do
    expect(results.to_a).to eq(
      [group_workflow, subgroup_project_workflow, finished_workflow, running_workflow]
    )
  end

  it 'leaves out sessions of other projects' do
    expect(results).not_to include(other_project_workflow)
  end

  context 'with a row limit' do
    let(:limit) { 1 }

    let_it_be(:older_group_workflow) do
      create(:duo_workflows_workflow, :running, namespace: group, user: user, created_at: 6.days.ago)
    end

    it 'returns at most that many rows from each of the project and namespace arms' do
      expect(results.to_a).to match_array([group_workflow, subgroup_project_workflow])
    end
  end

  context 'with statuses' do
    let(:statuses) { [running_workflow.status, subgroup_project_workflow.status] }
    let(:scope) { super().in_statuses(statuses) }

    it 'returns only the sessions in those statuses' do
      expect(results.to_a).to match_array([group_workflow, subgroup_project_workflow, running_workflow])
    end

    context 'with a row limit' do
      let(:limit) { 1 }

      it 'returns the newest project session across the statuses' do
        expect(results.to_a).to match_array([group_workflow, subgroup_project_workflow])
      end
    end
  end

  context 'with duplicate statuses' do
    let(:statuses) { [running_workflow.status, running_workflow.status] }
    let(:scope) { super().in_statuses(statuses) }

    it 'returns each session once' do
      expect(results.to_a).to match_array([group_workflow, running_workflow])
    end
  end

  context 'with statuses and a scope that does not filter by them' do
    let(:statuses) { [subgroup_project_workflow.status] }

    it 'applies the statuses to the namespace arm too' do
      expect(results.to_a).to eq([subgroup_project_workflow])
    end
  end

  context 'when ordered by updated_at' do
    let(:scope) { Ai::DuoWorkflows::Workflow.order_by_with_id_tie_breaker('updated_desc', :desc) }

    before_all do
      Ai::DuoWorkflows::Workflow.where(id: finished_workflow.id).update_all(updated_at: 1.hour.ago)
      Ai::DuoWorkflows::Workflow.where(id: running_workflow.id).update_all(updated_at: 2.hours.ago)
      Ai::DuoWorkflows::Workflow.where(id: subgroup_project_workflow.id).update_all(updated_at: 3.hours.ago)
      Ai::DuoWorkflows::Workflow.where(id: group_workflow.id).update_all(updated_at: 4.hours.ago)
    end

    it 'returns the sessions by last update, newest first' do
      expect(results.to_a).to eq(
        [finished_workflow, running_workflow, subgroup_project_workflow, group_workflow]
      )
    end

    context 'with statuses' do
      let(:statuses) { [running_workflow.status, finished_workflow.status] }
      let(:scope) { super().in_statuses(statuses) }

      it 'returns the sessions in those statuses by last update, newest first' do
        expect(results.to_a).to eq([finished_workflow, running_workflow, group_workflow])
      end
    end
  end

  context 'when the scope filters the sessions' do
    let(:scope) { super().in_statuses(finished_workflow.status) }

    it 'applies the filter to both arms' do
      expect(results.to_a).to eq([finished_workflow])
    end
  end
end
