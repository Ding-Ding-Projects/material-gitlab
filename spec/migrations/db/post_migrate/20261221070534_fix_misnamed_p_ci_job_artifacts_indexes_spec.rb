# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe FixMisnamedPCiJobArtifactsIndexes, feature_category: :job_artifacts do
  let(:migration) { described_class.new }
  let(:table_name) { described_class::TABLE_NAME }
  let(:indexes) { described_class::INDEXES_TO_RENAME }

  def expect_current_index_names
    indexes.each do |index|
      expect(migration.index_exists?(table_name, index[:columns], name: index[:new_name])).to be(true)
    end
  end

  describe '#up' do
    context 'when both indexes have their old names' do
      before do
        indexes.each do |index|
          migration.rename_index(table_name, index[:new_name], index[:old_name])
        end
      end

      it 'renames both indexes', :aggregate_failures do
        migrate!

        indexes.each do |index|
          expect(migration.index_exists?(table_name, index[:columns], name: index[:old_name])).to be(false)
          expect(migration.index_exists?(table_name, index[:columns], name: index[:new_name])).to be(true)
        end
      end
    end

    context 'when both indexes already have their current names' do
      it 'keeps both names without raising an error', :aggregate_failures do
        expect { migrate! }.not_to raise_error

        expect_current_index_names
      end
    end

    context 'when one index has neither its old nor its current name' do
      before do
        migration.rename_index(table_name, indexes.first[:new_name], 'tmp_name_for_spec')
      end

      after do
        migration.rename_index(table_name, 'tmp_name_for_spec', indexes.first[:new_name])
      end

      it 'skips that index and leaves the other index unchanged', :aggregate_failures do
        expect { migrate! }.not_to raise_error

        expect(migration.index_exists?(table_name, indexes.last[:columns], name: indexes.last[:new_name])).to be(true)
      end
    end

    context 'when only the project ID and ID index has its old name' do
      it 'renames that index and leaves the ID index unchanged', :aggregate_failures do
        columns, old_name, new_name = indexes.last.values_at(:columns, :old_name, :new_name)
        migration.rename_index(table_name, new_name, old_name)

        migrate!

        expect(migration.index_exists?(table_name, columns, name: old_name)).to be(false)
        expect_current_index_names
      end
    end

    it 'keeps the current index names when run twice', :aggregate_failures do
      old_name, new_name = indexes.first.values_at(:old_name, :new_name)
      migration.rename_index(table_name, new_name, old_name)
      migrate!
      schema_migrate_down!

      expect { migrate! }.not_to raise_error
      expect_current_index_names
    end
  end

  describe '#down' do
    it 'does not restore the old index names', :aggregate_failures do
      migrate!
      schema_migrate_down!

      expect_current_index_names
    end
  end
end
