# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Cells::EncryptionKeyRotationsPresenter, feature_category: :cell do
  include DbKeyBaseHelpers

  subject(:presenter) { described_class.new }

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }
  let(:table_names) { %w[web_hooks integrations ci_variables application_settings] }

  let(:key_family) { presenter.key_families.sole }

  # Computed once per example: the rotation ID runs a slow key derivation
  let(:rotation_state) do
    Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
      Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id, key_family: :db_key_base
    )
  end

  before do
    stub_db_key_base_keys(old_key, new_key)
    # The registry eager loads every model, which the RotationTables specs cover
    allow(Gitlab::Encryption::DbKeyBaseRotation::RotationTables).to receive(:in_order)
      .and_return(table_names.map { |name| instance_double(Gitlab::Encryption::DbKeyBaseRotation::Table, name: name) })
  end

  describe '#key_families' do
    context 'with one key' do
      before do
        stub_db_key_base_keys(old_key)
      end

      it 'has no rotation' do
        expect(key_family).to have_attributes(
          key_family: 'db_key_base', status: 'no_rotation', rotation_id: nil, first_seen_at: nil,
          completed_at: nil, completed?: false, tables: [], tables_count: 0
        )
      end
    end

    context 'when the rotation was not seen yet' do
      it 'is not started, with every table on its first pass', :aggregate_failures do
        expect(key_family).to have_attributes(
          key_family: 'db_key_base', status: 'not_started',
          rotation_id: Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id,
          first_seen_at: nil, completed_at: nil, completed?: false
        )
        expect(key_family.tables).to eq(
          table_names.map { |name| described_class::Table.new(table_name: name, status: 'first_pass', pass: 0) }
        )
      end

      it 'does not record the rotation' do
        expect { presenter.key_families }.not_to change { Cells::EncryptionKeyRotation.count }
      end

      it 'only reads the rotation' do
        expect { presenter.key_families }.not_to exceed_query_limit(1)
      end
    end

    context 'when the rotation is in progress' do
      let!(:first_seen_at) { rotation_state.record_first_seen! }

      before do
        rotation_state.pass_finished!('web_hooks', 0)
        rotation_state.found_rows!('integrations', 1)
        rotation_state.pass_finished!('integrations', 1)
        rotation_state.finish_table!('ci_variables', :done)
        rotation_state.finish_table!('application_settings', :exhausted)
      end

      it 'is each table status or the pass it is on', :aggregate_failures do
        expect(key_family).to have_attributes(
          status: 'in_progress', first_seen_at: first_seen_at, completed_at: nil, completed: false,
          tables_count: 4, done_tables_count: 1, exhausted_tables_count: 1
        )
        expect(key_family.tables.map(&:to_h)).to eq([
          { table_name: 'web_hooks', status: 'verification', pass: 1 },
          { table_name: 'integrations', status: 'verification', pass: 2 },
          { table_name: 'ci_variables', status: 'done', pass: nil },
          { table_name: 'application_settings', status: 'exhausted', pass: nil }
        ])
      end

      it 'ignores the tables of another rotation' do
        Gitlab::Encryption::DbKeyBaseRotation::RotationState.new('other rotation').finish_table!('web_hooks', :done)

        expect(key_family.tables.first.status).to eq('verification')
      end
    end

    context 'when the rotation is complete' do
      it 'is completed with its time' do
        rotation_state.record_first_seen!
        table_names.each { |name| rotation_state.finish_table!(name, :done) }
        completed_at = freeze_time do
          rotation_state.complete!
          Time.current
        end

        expect(key_family).to have_attributes(
          status: 'completed', completed?: true, completed_at: completed_at, done_tables_count: 4
        )
      end
    end

    it 'reads the rotation and all its tables in two queries' do
      rotation_state.record_first_seen!
      table_names.each { |name| rotation_state.finish_table!(name, :done) }

      expect { described_class.new.key_families }.not_to exceed_query_limit(2)
    end
  end
end
