# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::RotationProgress, feature_category: :cell do
  include DbKeyBaseHelpers
  using RSpec::Parameterized::TableSyntax

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }

  let(:planner) { Database::DbKeyBaseReencryptionPlannerWorker }
  let(:tables) { Gitlab::Encryption::DbKeyBaseRotation::Registry.tables }
  let(:table) { tables.find { |table| table.name == 'web_hooks' } }
  let(:rotation_id) { Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id }
  let(:state) { Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(rotation_id) }
  let(:counts_class) { Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor::Counts }

  subject(:progress) { described_class.new(table, state: state) }

  before do
    stub_db_key_base_keys(old_key, new_key)
  end

  def operation(table_name = 'web_hooks')
    Gitlab::Database::BackgroundOperation::WorkerCellLocal.find_by!(table_name: table_name)
  end

  def create_job(status:, max_cursor:, affected_rows:, worker: operation)
    create(:background_operation_job_cell_local, worker: worker, worker_partition: worker.partition,
      status: status, min_cursor: [1], max_cursor: max_cursor, metrics: { affected_rows: affected_rows })
  end

  it 'reports the first pass when nothing is enqueued', :aggregate_failures do
    expect(progress.status).to eq(:not_enqueued)
    expect(progress.pass_number).to eq(0)
    expect(progress).to be_enqueueable
    expect(progress.cursor).to be_nil
    expect(progress.counts).to eq(counts_class.zero)
  end

  context 'with an operation of the first pass' do
    before do
      planner.new.perform(%w[web_hooks])
    end

    it 'reports its status and the outcomes of its succeeded jobs', :aggregate_failures do
      create_job(status: 3, max_cursor: [5],
        affected_rows: { update_all: [2, 1], skipped: [0, 1], conflict: [1, 0], error: [0, 0] })
      create_job(status: 3, max_cursor: [9],
        affected_rows: { update_all: [3], skipped: [0], conflict: [0], error: [1] })
      create_job(status: 2, max_cursor: [12], affected_rows: { update_all: [7] })

      expect(progress.status).to eq(:queued)
      expect(progress).not_to be_enqueueable
      expect(progress.cursor).to eq([12])
      expect(progress.counts.to_h).to eq(reencrypted: 6, skipped: 1, conflict: 1, error: 1, rejected: 0)
    end

    it 'has no cursor before its first job' do
      expect(progress.cursor).to be_nil
    end

    it 'counts jobs without outcome metrics as zero' do
      create_job(status: 3, max_cursor: [5], affected_rows: {})

      expect(progress.counts).to eq(counts_class.zero)
    end

    it 'ignores the operations of another rotation' do
      other_state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new('abcd')

      expect(described_class.new(table, state: other_state).status).to eq(:not_enqueued)
    end

    it 'can be enqueued again once every operation failed' do
      operation.execute!
      operation.failure!

      expect(progress).to be_enqueueable
    end

    it 'reports a stopped operation', :aggregate_failures do
      operation.execute!
      operation.stop!

      expect(progress.status).to eq(:stopped)
      expect(progress).not_to be_enqueueable
    end
  end

  context 'when the first pass finished' do
    before do
      state.pass_finished!('web_hooks', 0)
    end

    it 'reports the first verification pass, then reads its operations', :aggregate_failures do
      expect(progress.pass_number).to eq(1)
      expect(progress.status).to eq(:not_enqueued)
      expect(progress).to be_enqueueable

      planner.new.perform(%w[web_hooks])

      expect(described_class.new(table, state: state).status).to eq(:queued)
    end
  end

  context 'when the planner stopped verifying the table' do
    let(:last_pass) { Database::DbKeyBaseReencryptionPlannerWorker::MAX_VERIFICATION_PASSES }

    # The planner records `:exhausted` on its next run when the last verification pass found rows
    where(:found_rows, :status) do
      false | :done
      true  | :exhausted
    end

    with_them do
      it 'reports no pass', :aggregate_failures do
        # The planner reaches the last pass only after the earlier verification passes found rows
        (1...last_pass).each { |pass_number| state.found_rows!('web_hooks', pass_number) }
        state.found_rows!('web_hooks', last_pass) if found_rows
        state.pass_finished!('web_hooks', last_pass)

        expect(progress.status).to eq(status)
        expect(progress.pass_number).to be_nil
        expect(progress).not_to be_enqueueable
        expect(progress.cursor).to be_nil
        expect(progress.counts).to eq(counts_class.zero)
      end
    end
  end

  context 'when the last verification pass only found rejected rows' do
    it 'reports the table exhausted, as the planner records it on its next run', :aggregate_failures do
      state.rejected_rows!('web_hooks', 1)
      state.pass_finished!('web_hooks', 1)

      expect(progress.status).to eq(:exhausted)
      expect(progress.pass_number).to be_nil
    end
  end

  context 'with a table in the CI database' do
    let(:table) { tables.find { |table| table.name == 'ci_variables' } }

    it 'reads its operations and jobs from the CI database', :aggregate_failures do
      skip_if_shared_database(:ci)

      planner.new.perform(%w[ci_variables])
      Gitlab::Database::SharedModel.using_connection(Ci::ApplicationRecord.connection) do
        create_job(status: 3, max_cursor: [7], affected_rows: { update_all: [4] }, worker: operation('ci_variables'))
      end

      expect(progress.status).to eq(:queued)
      expect(progress.cursor).to eq([7])
      expect(progress.counts.reencrypted).to eq(4)
    end
  end
end
