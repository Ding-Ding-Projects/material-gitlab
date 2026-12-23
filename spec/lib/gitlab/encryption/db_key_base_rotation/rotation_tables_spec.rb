# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::RotationTables, feature_category: :cell do
  # A family without an entry would raise KeyError only when the planner runs for it
  it 'has table lists for every key family' do
    [described_class::FIRST_TABLES, described_class::LAST_TABLES, described_class::SKIPPED_TABLES].each do |lists|
      expect(lists.keys).to match_array(Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.names)
    end
  end

  # A misspelled or dropped table would silently lose its place in the order
  it 'only lists tables with columns of their key family', if: Gitlab.ee? do
    Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.names.each do |key_family|
      listed = described_class::FIRST_TABLES.fetch(key_family) + described_class::LAST_TABLES.fetch(key_family)

      expect(listed - described_class.in_order(key_family: key_family).map(&:name)).to be_empty
    end
  end

  describe '.in_order' do
    it 'is every table except p_ci_builds, and the tables with encrypted files' do
      registry_table_names = Gitlab::Encryption::DbKeyBaseRotation::Registry.tables.map(&:name) - %w[p_ci_builds]

      expect(described_class.in_order.map(&:name))
        .to match_array(registry_table_names + %w[terraform_state_versions ci_pipeline_artifacts])
    end

    it 'has the tables with encrypted files when given' do
      expect(described_class.in_order(%w[ci_pipeline_artifacts web_hooks]).map(&:name))
        .to eq(%w[web_hooks ci_pipeline_artifacts])
    end

    it 'only has the given tables' do
      expect(described_class.in_order(%w[web_hooks ci_variables]).map(&:name)).to eq(%w[ci_variables web_hooks])
    end

    it 'raises for a table without encrypted columns or files' do
      expect { described_class.in_order(%w[web_hooks unknown_table]) }
        .to raise_error(ArgumentError, 'No column or file encrypted with db_key_base in unknown_table')
    end

    it 'raises for p_ci_builds' do
      expect { described_class.in_order(%w[web_hooks p_ci_builds]) }
        .to raise_error(ArgumentError, 'p_ci_builds is not re-encrypted: its tokens age out')
    end

    it 'orders sensitive tables first, then tables with tokens, and huge tables last', :aggregate_failures do
      names = described_class.in_order.map(&:name)

      first_tables = described_class::FIRST_TABLES.fetch('db_key_base')
      last_tables = described_class::LAST_TABLES.fetch('db_key_base')

      expect(names.first(first_tables.size)).to eq(first_tables)
      expect(names.last(last_tables.size)).to eq(last_tables)
      expect(names.index('deploy_tokens')).to be < names.index('chat_names')
      expect(names.index('chat_names')).to be < names.index('terraform_state_versions')
      expect(names.index('terraform_state_versions')).to be < names.index('ci_pipeline_artifacts')
    end

    context 'with the active_record_encryption key family' do
      it 'is every table with Active Record Encryption columns, without tables with encrypted files' do
        registry_tables = Gitlab::Encryption::DbKeyBaseRotation::Registry.tables(key_family: 'active_record_encryption')

        expect(described_class.in_order(key_family: 'active_record_encryption').map(&:name))
          .to match_array(registry_tables.map(&:name))
      end

      it 'orders the sensitive tables first and the CI input tables last', :aggregate_failures do
        names = described_class.in_order(key_family: 'active_record_encryption').map(&:name)

        # The EE tables are missing in CE
        first_tables = described_class::FIRST_TABLES.fetch('active_record_encryption') & names

        expect(names.first(first_tables.size)).to eq(first_tables)
        expect(names.first(2)).to eq(%w[application_settings secrets_management_recovery_keys]) if Gitlab.ee?
        expect(names.last(2)).to eq(%w[ci_pipeline_schedule_inputs p_ci_job_inputs])
      end

      it 'raises for a table without Active Record Encryption columns' do
        expect { described_class.in_order(%w[ci_variables], key_family: 'active_record_encryption') }
          .to raise_error(ArgumentError, 'No column or file encrypted with active_record_encryption in ci_variables')
      end
    end

    it 'raises for an unknown key family' do
      expect { described_class.in_order(key_family: 'other_family') }
        .to raise_error(ArgumentError, 'Unknown key family: "other_family"')
    end
  end
end
