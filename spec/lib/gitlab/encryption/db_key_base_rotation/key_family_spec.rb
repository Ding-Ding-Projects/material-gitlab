# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::KeyFamily, feature_category: :cell do
  include DbKeyBaseHelpers

  let(:db_key_base) { described_class.find!('db_key_base') }
  let(:active_record_encryption) { described_class.find!(:active_record_encryption) }

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }
  let!(:old_ar_key) { ActiveRecord::Encryption.key_provider.encryption_key }
  let(:new_ar_key) { new_active_record_encryption_key }

  describe '.names' do
    it 'is the name of every family' do
      expect(described_class.names).to eq(%w[db_key_base active_record_encryption])
    end
  end

  describe '.find!' do
    it 'raises for an unknown family' do
      expect { described_class.find!('other_family') }
        .to raise_error(ArgumentError, 'Unknown key family: "other_family"')
    end
  end

  describe '#files?' do
    it 'is true for db_key_base only' do
      expect([db_key_base.files?, active_record_encryption.files?]).to eq([true, false])
    end
  end

  describe '#auto_start?' do
    it 'is true for every family' do
      expect([db_key_base.auto_start?, active_record_encryption.auto_start?]).to eq([true, true])
    end
  end

  describe '#rotating?' do
    it 'is true with more than one key', :aggregate_failures do
      stub_db_key_base_keys(old_key)
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)

      expect(db_key_base).not_to be_rotating
      expect(active_record_encryption).to be_rotating
    end
  end

  describe '#current_rotation_id' do
    it 'differs for every ordered set of keys' do
      ids = [[old_ar_key, new_ar_key], [new_ar_key, old_ar_key], [new_ar_key]].map do |keys|
        stub_active_record_encryption_keys(*keys)
        active_record_encryption.current_rotation_id
      end

      expect(ids.uniq.size).to eq(3)
    end

    it 'is the same for the same keys' do
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)
      id = active_record_encryption.current_rotation_id

      stub_active_record_encryption_keys(old_ar_key, new_ar_key)

      expect(active_record_encryption.current_rotation_id).to eq(id).and match(/\A\h{16}\z/)
    end

    it 'does not change when the keys of another family change', :aggregate_failures do
      stub_db_key_base_keys(old_key)
      stub_active_record_encryption_keys(old_ar_key)
      ids = [db_key_base.current_rotation_id, active_record_encryption.current_rotation_id]

      stub_db_key_base_keys(old_key, new_key)

      expect(active_record_encryption.current_rotation_id).to eq(ids.last)

      stub_db_key_base_keys(old_key)
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)

      expect(db_key_base.current_rotation_id).to eq(ids.first)
    end

    it 'differs between families with the same secrets' do
      secret = SecureRandom.random_bytes(32)
      stub_db_key_base_keys(secret)
      stub_active_record_encryption_keys(ActiveRecord::Encryption::Key.new(secret))

      expect(active_record_encryption.current_rotation_id).not_to eq(db_key_base.current_rotation_id)
    end
  end

  describe '#encrypted_columns' do
    it 'has the attr_encrypted and token columns for db_key_base' do
      expect(db_key_base.encrypted_columns(ApplicationSetting).map(&:class).uniq).to contain_exactly(
        Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn, Gitlab::Encryption::DbKeyBaseRotation::TokenColumn
      )
    end

    it 'has the encrypts columns for active_record_encryption', :aggregate_failures do
      columns = active_record_encryption.encrypted_columns(ApplicationSetting)

      expect(columns).to all(be_a(Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn))
      expect(columns.flat_map(&:columns)).to include('o11y_provisioner_api_key', 'tmp_asset_proxy_secret_key')
    end
  end
end
