# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::FeatureFlags, feature_category: :database do
  describe '.blocking_feature_flag' do
    it 'returns nothing when every flag allows the sync' do
      expect(described_class.blocking_feature_flag('main')).to be_nil
    end

    it 'puts the DDL kill switch first' do
      stub_feature_flags(disallow_database_ddl_feature_flags: true, partition_manager_sync_partitions: false)

      expect(described_class.blocking_feature_flag('main')).to eq(:disallow_database_ddl_feature_flags)
    end

    it 'returns the global flag when it is disabled' do
      stub_feature_flags(partition_manager_sync_partitions: false, partition_manager_sync_partitions_main: false)

      expect(described_class.blocking_feature_flag('main')).to eq(:partition_manager_sync_partitions)
    end

    it 'falls back to the flag of the database' do
      stub_feature_flags(partition_manager_sync_partitions_main: false)

      expect(described_class.blocking_feature_flag('main')).to eq(:partition_manager_sync_partitions_main)
    end
  end

  describe '.blocking_feature_flag for each database' do
    using RSpec::Parameterized::TableSyntax

    where(:database_name, :flag) do
      'main' | :partition_manager_sync_partitions_main
      'ci'   | :partition_manager_sync_partitions_ci
      'sec'  | :partition_manager_sync_partitions_sec
      'pm'   | :partition_manager_sync_partitions_pm
    end

    with_them do
      it 'returns the flag of the database when it is disabled' do
        stub_feature_flags(flag => false)

        expect(described_class.blocking_feature_flag(database_name)).to eq(flag)
      end
    end

    it 'returns nothing without a database or for one without a flag', :aggregate_failures do
      expect(described_class.blocking_feature_flag(nil)).to be_nil
      expect(described_class.blocking_feature_flag('embedding')).to be_nil
    end
  end

  describe '.unless_ff_gated' do
    it 'yields and returns nothing when the database flag is enabled', :aggregate_failures do
      yielded = false

      result = described_class.unless_ff_gated('main', 'Skipping') do
        yielded = true
        :block_value
      end

      expect(yielded).to be(true)
      expect(result).to be_nil
    end

    it 'logs and returns the flag instead of yielding when the database flag is disabled', :aggregate_failures do
      stub_feature_flags(partition_manager_sync_partitions_ci: false)

      expect(Gitlab::AppLogger).to receive(:warn).with(
        message: 'Skipping', feature_flag: :partition_manager_sync_partitions_ci, database_name: 'ci'
      )

      expect do |block|
        expect(described_class.unless_ff_gated('ci', 'Skipping', &block)).to eq(:partition_manager_sync_partitions_ci)
      end.not_to yield_control
    end
  end
end
