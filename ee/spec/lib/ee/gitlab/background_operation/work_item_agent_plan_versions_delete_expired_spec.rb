# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundOperation::WorkItemAgentPlanVersionsDeleteExpired, :freeze_time,
  feature_category: :team_planning do
  let_it_be(:project) { create(:project) }

  let(:versions) { WorkItems::AgentPlanVersion }
  let(:expired) { described_class::RETENTION_PERIOD.ago - 1.day }
  let(:retained) { described_class::RETENTION_PERIOD.ago + 1.day }

  def operation(max_id: versions.maximum(:id))
    described_class.new(
      min_cursor: [versions.minimum(:id)],
      max_cursor: [max_id],
      batch_table: :work_item_agent_plan_versions,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: ::ApplicationRecord.connection
    )
  end

  def create_plan
    create(:work_item_agent_plan, work_item: create(:work_item, project: project), content: 'Plan')
  end

  def create_version(plan, created_at:)
    create(:work_item_agent_plan_version, agent_plan: plan, content: 'Version', created_at: created_at)
  end

  describe '#perform' do
    it 'destroys the versions created before the retention period across sub-batches, with their files',
      :aggregate_failures do
      plan = create_plan
      expired_versions = Array.new(3) { create_version(plan, created_at: expired) }
      kept = create_version(plan, created_at: retained)
      file = expired_versions.first.content_file

      operation.perform

      expect(versions.all).to contain_exactly(kept)
      expect(file.exists?).to be(false)
    end

    it 'keeps the current version of a plan when it is older than the retention period' do
      plan = create_plan
      current = create_version(plan, created_at: expired)
      plan.update_column(:current_version_id, current.id)

      operation.perform

      expect(versions.all).to contain_exactly(current)
    end

    it 'leaves expired versions beyond the job cursor range for a later job' do
      plan = create_plan
      in_range = create_version(plan, created_at: expired)
      out_of_range = create_version(plan, created_at: expired)

      operation(max_id: in_range.id).perform

      expect(versions.all).to contain_exactly(out_of_range)
    end

    it 'records the versions destroyed in each sub-batch' do
      plan = create_plan
      create_version(plan, created_at: expired)
      create_version(plan, created_at: expired)
      create_version(plan, created_at: expired)

      operation_run = operation
      operation_run.perform

      expect(operation_run.batch_metrics.affected_rows[:destroy]).to eq([2, 1])
    end
  end

  it 'uses the retention window the table declares' do
    policy = Gitlab::Database::RetentionPolicy.from_file(
      Rails.root.join('db/docs/data_retention/work_item_agent_plan_versions.yml')
    )

    expect(described_class::RETENTION_PERIOD).to eq(policy.retention_window.days)
  end
end
