# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::OperationSlots, feature_category: :cell do
  using RSpec::Parameterized::TableSyntax

  let(:planner) { Database::DbKeyBaseReencryptionPlannerWorker }
  let(:key_family) { Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.find!('db_key_base') }
  let(:rotation_id) { 'abcd1234' }
  let(:table) { Gitlab::Encryption::DbKeyBaseRotation::RotationTables.in_order(%w[web_hooks]).sole }
  let(:job_class_name) { Gitlab::BackgroundOperation::ReencryptEncryptedColumns.job_class_name(table) }

  subject(:slots) { described_class.new(key_family, rotation_id) }

  before do
    stub_const("#{planner}::MAX_UNFINISHED_OPERATIONS", 1)
  end

  def create_operation(job_arguments, status: :queued, job_class_name: self.job_class_name)
    create(:background_operation_worker_cell_local, status,
      job_class_name: job_class_name, table_name: table.name, column_name: table.key_columns.first,
      job_arguments: job_arguments)
  end

  describe '#take?' do
    it 'takes the free slots of the database', :aggregate_failures do
      expect(slots.take?(table)).to be(true)
      expect(slots.take?(table)).to be(false)
    end

    it 'counts an unfinished operation of a verification pass' do
      create_operation(planner.job_arguments(rotation_id, planner::MAX_VERIFICATION_PASSES, key_family))

      expect(slots.take?(table)).to be(false)
    end

    where(:case_name, :family_name, :operation_rotation_id, :status, :other_job_class) do
      'finished'             | 'db_key_base'  | 'abcd1234' | :finished | false
      'of another rotation'  | 'db_key_base'  | 'efgh5678' | :queued   | false
      'of another family'    | 'other_family' | 'abcd1234' | :queued   | false
      'of another job class' | 'db_key_base'  | 'abcd1234' | :queued   | true
    end

    with_them do
      it 'leaves out an operation that is not an unfinished one of the rotation' do
        create_operation([family_name, operation_rotation_id], status: status,
          job_class_name: other_job_class ? 'DummyTest' : job_class_name)

        expect(slots.take?(table)).to be(true)
      end
    end
  end
end
