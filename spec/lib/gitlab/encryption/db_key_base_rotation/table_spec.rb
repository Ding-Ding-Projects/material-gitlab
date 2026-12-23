# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::Table, feature_category: :cell do
  let(:hook_columns) do
    [
      Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(WebHook, :url),
      Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(WebHook, :token)
    ]
  end

  describe '#columns' do
    it 'lists every stored column' do
      table = described_class.new('web_hooks', WebHook, hook_columns)

      expect(table.columns).to eq(%w[encrypted_url encrypted_url_iv encrypted_token encrypted_token_iv])
    end
  end

  describe '#stale_rows_condition' do
    let(:credential_columns) do
      %i[access_token refresh_token].map do |attribute|
        Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn.new(Import::UserCredential, attribute)
      end
    end

    it 'ORs the conditions of the columns' do
      table = described_class.new('import_user_credentials', Import::UserCredential, credential_columns)

      expect(table.stale_rows_condition).to eq(
        "(#{credential_columns.map(&:stale_rows_condition).join(' OR ')})")
    end

    it 'is nil when a column has no condition' do
      allow(credential_columns.last).to receive(:stale_rows_condition).and_return(nil)
      table = described_class.new('import_user_credentials', Import::UserCredential, credential_columns)

      expect(table.stale_rows_condition).to be_nil
    end

    it 'is nil for db_key_base columns' do
      expect(described_class.new('web_hooks', WebHook, hook_columns).stale_rows_condition).to be_nil
    end
  end

  describe '#key_columns' do
    it 'is the primary key' do
      expect(described_class.new('web_hooks', WebHook, hook_columns).key_columns).to eq(%w[id])
    end

    it 'adds the partition key of partitioned tables' do
      table = described_class.new('p_ci_builds', CommitStatus, [])

      expect(table.key_columns).to eq(%w[id partition_id])
    end

    it 'adds a partition key that is not partition_id' do
      expect(described_class.new('ci_runners', Ci::Runner, []).key_columns).to eq(%w[id runner_type])
    end

    it 'ignores a partition_id column outside the primary key' do
      expect(described_class.new('ci_job_variables', Ci::JobVariable, []).key_columns).to eq(%w[id])
    end
  end
end
