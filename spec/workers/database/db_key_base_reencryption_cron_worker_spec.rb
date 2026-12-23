# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Database::DbKeyBaseReencryptionCronWorker, feature_category: :cell do
  include DbKeyBaseHelpers

  let(:worker) { described_class.new }
  let(:planner) { Database::DbKeyBaseReencryptionPlannerWorker }

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }
  let!(:old_ar_key) { ActiveRecord::Encryption.key_provider.encryption_key }
  let(:new_ar_key) { new_active_record_encryption_key }

  def rotation_state
    Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
      Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id, key_family: :db_key_base
    )
  end

  def ar_rotation_state
    Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
      Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id('active_record_encryption'),
      key_family: :active_record_encryption
    )
  end

  before do
    stub_db_key_base_keys(old_key, new_key)
    stub_active_record_encryption_keys(old_ar_key)
  end

  it_behaves_like 'an idempotent worker'

  context 'with two keys' do
    it 'does not start the re-encryption before the start delay' do
      expect(planner).not_to receive(:perform_async)

      worker.perform
      travel_to((described_class::START_DELAY - 1.minute).from_now) { worker.perform }
    end

    it 'starts the re-encryption after the start delay' do
      worker.perform

      expect(planner).to receive(:perform_async).with(nil)

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end

    it 'does not enqueue another planner while one is scheduled', :clean_gitlab_redis_queues_metadata do
      worker.perform

      Sidekiq::Testing.fake! do
        planner.perform_in(planner::RESCHEDULE_DELAY, nil)

        travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }

        expect(planner.jobs.size).to eq(1)
      end
    end

    it 'waits again for a new rotation' do
      worker.perform
      stub_db_key_base_keys(old_key, new_key, SecureRandom.hex(64))

      expect(planner).not_to receive(:perform_async)

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end

    it 'does nothing once the rotation is complete' do
      worker.perform
      rotation_state.complete!

      expect(planner).not_to receive(:perform_async)

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end
  end

  context 'with two Active Record Encryption keys' do
    before do
      stub_db_key_base_keys(new_key)
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)
    end

    it 'starts the re-encryption of that family after its start delay' do
      worker.perform

      expect(planner).to receive(:perform_async).with(nil, 'active_record_encryption')

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end

    it 'does nothing once the rotation of that family is complete' do
      worker.perform
      ar_rotation_state.complete!

      expect(planner).not_to receive(:perform_async)

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end
  end

  context 'with two keys of a family that is not started automatically' do
    before do
      stub_db_key_base_keys(new_key)
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)
      allow(Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.find!('active_record_encryption'))
        .to receive(:auto_start?).and_return(false)
    end

    it 'does not start the re-encryption of that family or record its rotation' do
      expect(planner).not_to receive(:perform_async)

      worker.perform
      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }

      expect(ar_rotation_state.first_seen_at).to be_nil
    end
  end

  context 'with two keys in both families' do
    before do
      stub_active_record_encryption_keys(old_ar_key, new_ar_key)
    end

    it 'waits for the start delay of each family' do
      worker.perform
      travel_to((described_class::START_DELAY - 1.hour).from_now) do
        stub_db_key_base_keys(old_key, new_key, SecureRandom.hex(64))
        worker.perform
      end

      expect(planner).to receive(:perform_async).with(nil, 'active_record_encryption')
      expect(planner).not_to receive(:perform_async).with(nil)

      travel_to((described_class::START_DELAY + 1.minute).from_now) { worker.perform }
    end
  end

  shared_examples 'does nothing' do
    it 'does not start the re-encryption or record the rotation' do
      expect(planner).not_to receive(:perform_async)
      expect(Gitlab::Encryption::DbKeyBaseRotation::RotationState).not_to receive(:new)

      worker.perform
    end
  end

  context 'with a single key' do
    before do
      stub_db_key_base_keys(new_key)
    end

    it_behaves_like 'does nothing'
  end

  context 'when the database is read-only' do
    before do
      allow(Gitlab::Database).to receive(:read_only?).and_return(true)
    end

    it_behaves_like 'does nothing'
  end
end
