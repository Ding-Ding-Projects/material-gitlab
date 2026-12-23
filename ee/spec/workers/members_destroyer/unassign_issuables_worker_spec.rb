# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MembersDestroyer::UnassignIssuablesWorker, feature_category: :user_management do
  let_it_be(:project) { create(:project) }
  let(:user) { create(:user) }
  let(:requesting_user) { create(:user, maintainer_of: project) }

  let(:worker) { described_class.new }
  let(:requirement_query) { /FROM "requirements"/ }

  shared_examples 'preserving requirement validation' do
    it 'reports a project mismatch and leaves an inaccessible requirement assigned', :aggregate_failures do
      stub_licensed_features(requirements: false)
      invalid_issue = create(:work_item, :requirement, project: project, assignees: [user])
      invalid_issue.requirement.update_column(:project_id, create(:project).id)
      valid_issue = create(:issue, project: project, assignees: [user])
      project_errors = {}

      allow_next_instances_of(Issues::UpdateService, 2) do |service|
        allow(service).to receive(:execute_without_rate_limiting).and_wrap_original do |execute, issue|
          execute.call(issue).tap do |result|
            project_errors[issue.id] = result.errors[:project_id]
          end
        end
      end

      perform_worker

      expect(project_errors.fetch(invalid_issue.id)).to include(/must belong to same project of its requirement object/)
      expect(invalid_issue.reload.assignees).to contain_exactly(user)
      expect(valid_issue.reload.assignees).to be_empty
      expect(worker.logging_extras).to include(
        'extra.members_destroyer_unassign_issuables_worker.still_assigned_issues_count' => 1
      )
    end
  end

  it 'loads requirements once per batch', :aggregate_failures do
    create(:issue, project: project, assignees: [user])
    control = ActiveRecord::QueryRecorder.new(skip_cached: true) { perform_worker }

    expect(control.log.grep(requirement_query).size).to eq(1)

    [3, 6].each do |size|
      create_list(:issue, size, project: project, assignees: [user])

      expect { perform_worker }
        .to issue_same_number_of_queries_as(control).for_query(requirement_query).ignoring_cached_queries
    end
  end

  it_behaves_like 'preserving requirement validation'

  context 'when requirement preloading is disabled' do
    before do
      stub_feature_flags(npzero_preload_requirement_in_unassign_issuables: false)
    end

    it 'loads requirements once per issue', :aggregate_failures do
      [1, 3, 6].each do |size|
        create_list(:issue, size, project: project, assignees: [user])

        recorder = ActiveRecord::QueryRecorder.new(skip_cached: true) { perform_worker }

        expect(recorder.log.grep(requirement_query).size).to eq(size)
      end
    end

    it_behaves_like 'preserving requirement validation'
  end

  def perform_worker
    worker.perform(user.id, project.id, 'Project', requesting_user.id)
  end
end
