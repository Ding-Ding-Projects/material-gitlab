# frozen_string_literal: true

require 'spec_helper'

# Examples that do not depend on the replicable model live here and run once against a dummy
# replicator, instead of once per replicator in 'a verifiable replicator'.
RSpec.describe Geo::VerifiableReplicator, feature_category: :geo_replication do
  include ::EE::GeoHelpers
  using RSpec::Parameterized::TableSyntax

  before_all do
    create_dummy_verifiable_model_tables
  end

  after(:all) do
    drop_dummy_verifiable_model_tables
  end

  let(:replicator_class) { Geo::DummyReplicator }
  let(:replicable_name) { replicator_class.replicable_name }
  let(:replication_feature_flag) { :geo_dummy_replication }
  let(:force_primary_checksumming_feature_flag) { :geo_dummy_force_primary_checksumming }
  let(:model_record) { DummyVerifiableModel.new }
  let(:replicator) { replicator_class.new(model_record: model_record) }

  before do
    stub_dummy_replicator_class(model_class: 'DummyVerifiableModel')
    stub_dummy_verifiable_model_class
    replicator_class.include(described_class)

    stub_feature_flag_definition(replication_feature_flag, type: 'ops')
    stub_feature_flag_definition(force_primary_checksumming_feature_flag, type: 'ops')
  end

  describe 'events' do
    it 'has checksum_succeeded event' do
      expect(replicator_class.supported_events).to include(:checksum_succeeded)
    end
  end

  describe '.verification_enabled?' do
    before do
      stub_feature_flags(
        replication_feature_flag => replication_enabled,
        force_primary_checksumming_feature_flag => force_primary_checksumming_enabled
      )
    end

    context 'on a Geo primary site' do
      before do
        stub_primary_site
      end

      where(:replication_enabled, :force_primary_checksumming_enabled, :expected) do
        true  | true  | true
        true  | false | true
        false | true  | true
        false | false | false
      end

      with_them do
        it { expect(replicator_class.verification_enabled?).to be(expected) }
      end
    end

    context 'on a Geo secondary site' do
      before do
        stub_secondary_site
      end

      where(:replication_enabled, :force_primary_checksumming_enabled, :expected) do
        true  | true  | true
        true  | false | true
        false | true  | false
        false | false | false
      end

      with_them do
        it { expect(replicator_class.verification_enabled?).to be(expected) }
      end
    end

    context 'when the site is neither a Geo primary nor a secondary' do
      let(:replication_enabled) { true }
      let(:force_primary_checksumming_enabled) { true }

      before do
        stub_geo_nodes_exist_but_none_match_current_node
      end

      it { expect(replicator_class.verification_enabled?).to be(false) }
    end
  end

  describe '.trigger_background_verification' do
    context 'when verification is enabled' do
      before do
        allow(replicator_class).to receive(:verification_enabled?).and_return(true)
      end

      shared_examples 'enqueues verification workers' do
        it 'enqueues VerificationBatchWorker' do
          expect(::Geo::VerificationBatchWorker).to receive(:perform_with_capacity).with(replicable_name)

          replicator_class.trigger_background_verification
        end

        it 'enqueues VerificationTimeoutWorker' do
          expect(::Geo::VerificationTimeoutWorker).to receive(:perform_async).with(replicable_name)

          replicator_class.trigger_background_verification
        end
      end

      context 'for a Geo secondary' do
        before do
          # VerificationBatchWorker reads the capacity of the current node, which stub_secondary_site leaves nil.
          stub_current_geo_node(build_stubbed(:geo_node))
          stub_secondary_site
        end

        it 'does not enqueue ReverificationBatchWorker' do
          expect(::Geo::ReverificationBatchWorker).not_to receive(:perform_with_capacity)

          replicator_class.trigger_background_verification
        end

        include_examples 'enqueues verification workers'
      end

      context 'for a Geo primary' do
        before do
          stub_current_geo_node(build_stubbed(:geo_node, :primary))
          stub_primary_site
        end

        it 'enqueues ReverificationBatchWorker' do
          expect(::Geo::ReverificationBatchWorker).to receive(:perform_with_capacity).with(replicable_name)

          replicator_class.trigger_background_verification
        end

        it 'enqueues VerificationStateBackfillWorker' do
          expect(::Geo::VerificationStateBackfillWorker).to receive(:perform_async).with(replicable_name)

          replicator_class.trigger_background_verification
        end

        include_examples 'enqueues verification workers'
      end
    end

    context 'when verification is disabled' do
      before do
        allow(replicator_class).to receive(:verification_enabled?).and_return(false)
      end

      it 'does not enqueue VerificationBatchWorker' do
        expect(::Geo::VerificationBatchWorker).not_to receive(:perform_with_capacity)

        replicator_class.trigger_background_verification
      end

      it 'does not enqueue VerificationTimeoutWorker' do
        expect(::Geo::VerificationTimeoutWorker).not_to receive(:perform_async)

        replicator_class.trigger_background_verification
      end
    end
  end

  describe '.backfill_verification_state_table' do
    context 'on a Geo secondary site' do
      before do
        stub_secondary_site
      end

      it 'returns false without calling Geo::VerificationStateBackfillService' do
        expect(Geo::VerificationStateBackfillService).not_to receive(:new)

        expect(replicator_class.backfill_verification_state_table).to be_falsy
      end
    end

    context 'on a Geo primary site' do
      let(:backfill_service) { instance_double(Geo::VerificationStateBackfillService, execute: true) }

      before do
        stub_primary_site
        stub_feature_flags(
          replication_feature_flag => replication_enabled,
          force_primary_checksumming_feature_flag => force_primary_checksumming_enabled
        )
        allow(Geo::VerificationStateBackfillService).to receive(:new).and_return(backfill_service)
      end

      where(:replication_enabled, :force_primary_checksumming_enabled, :service_calls) do
        true  | true  | 1
        true  | false | 1
        false | true  | 1
        false | false | 0
      end

      with_them do
        it 'calls Geo::VerificationStateBackfillService only when verification is enabled' do
          replicator_class.backfill_verification_state_table

          expect(Geo::VerificationStateBackfillService).to have_received(:new).exactly(service_calls).times
          expect(backfill_service).to have_received(:execute).exactly(service_calls).times
        end
      end
    end
  end

  describe '.verify_batch' do
    context 'when there are records needing verification' do
      let(:another_replicator) { double('another_replicator', verify: true) } # rubocop:disable RSpec/VerifiedDoubles -- only #verify is used
      let(:replicators) { [replicator, another_replicator] }

      before do
        allow(replicator_class).to receive(:replicator_batch_to_verify).and_return(replicators)
      end

      it 'calls #verify on each replicator' do
        expect(replicator).to receive(:verify)
        expect(another_replicator).to receive(:verify)

        replicator_class.verify_batch
      end

      context 'when a record in the batch was deleted before it was verified' do
        let(:deleted_replicator) { replicator_class.new(model_record_id: non_existing_record_id) }
        let(:replicators) { [deleted_replicator, another_replicator] }

        before do
          stub_primary_site
        end

        it 'logs the deleted record and verifies the rest of the batch' do
          expect(replicator_class).to receive(:log_info).with(
            'Skipping verification because the record was deleted',
            replicable_name: replicable_name,
            model_record_id: non_existing_record_id
          )
          expect(another_replicator).to receive(:verify)

          expect { replicator_class.verify_batch }.not_to raise_error
        end
      end
    end
  end

  describe '.remaining_verification_batch_count' do
    it 'converts needs_verification_count to number of batches' do
      expected_limit = 40
      expect(replicator_class).to receive(:needs_verification_count).with(limit: expected_limit).and_return(21)

      expect(replicator_class.remaining_verification_batch_count(max_batch_count: 4)).to eq(3)
    end
  end

  describe '.remaining_reverification_batch_count' do
    it 'converts needs_reverification_count to number of batches' do
      expected_limit = 4000
      expect(replicator_class).to receive(:needs_reverification_count).with(limit: expected_limit).and_return(1500)

      expect(replicator_class.remaining_reverification_batch_count(max_batch_count: 4)).to eq(2)
    end
  end

  describe '.reverify_batch!' do
    it 'calls #reverify_batch' do
      expect(replicator_class).to receive(:reverify_batch)
        .with(batch_size: described_class::DEFAULT_REVERIFICATION_BATCH_SIZE)

      replicator_class.reverify_batch!
    end
  end

  describe '.model_record_id_batch_to_verify' do
    let(:pending_ids) { [1, 2] }

    before do
      allow(replicator_class).to receive(:verification_batch_size).and_return(verification_batch_size)
      allow(replicator_class).to receive(:verification_pending_batch)
        .with(batch_size: verification_batch_size).and_return(pending_ids)
    end

    context 'when the batch is filled by pending rows' do
      let(:verification_batch_size) { 2 }

      it 'returns IDs of pending rows' do
        expect(replicator_class.model_record_id_batch_to_verify).to eq(pending_ids)
      end

      it 'does not call .verification_failed_batch' do
        expect(replicator_class).not_to receive(:verification_failed_batch)

        replicator_class.model_record_id_batch_to_verify
      end
    end

    context 'when that batch is not filled by pending rows' do
      let(:failed_ids) { [3, 4, 5] }
      let(:verification_batch_size) { 5 }

      it 'includes IDs of failed rows' do
        remaining_capacity = verification_batch_size - pending_ids.size

        allow(replicator_class).to receive(:verification_failed_batch)
          .with(batch_size: remaining_capacity).and_return(failed_ids)

        result = replicator_class.model_record_id_batch_to_verify

        expect(result).to include(*pending_ids)
        expect(result).to include(*failed_ids)
      end
    end
  end

  # The query class is the model on a primary and the registry on a secondary.
  describe 'batch queries delegated to the verification query class' do
    let(:registry_class) { double('registry_class') } # rubocop:disable RSpec/VerifiedDoubles -- the dummy replicator has no registry class

    before do
      allow(replicator_class).to receive(:registry_class).and_return(registry_class)
    end

    where(:query_method) do
      %i[verification_pending_batch verification_failed_batch fail_verification_timeouts]
    end

    with_them do
      context 'when current node is a primary' do
        it 'delegates to the model class of the replicator' do
          stub_primary_site

          expect(replicator_class.model).to receive(query_method)

          replicator_class.public_send(query_method)
        end
      end

      context 'when current node is a secondary' do
        it 'delegates to the registry class of the replicator' do
          stub_secondary_site

          expect(registry_class).to receive(query_method)

          replicator_class.public_send(query_method)
        end
      end
    end
  end

  describe '#verify' do
    it 'wraps the checksum calculation in track_checksum_attempt!' do
      tracker = double('tracker') # rubocop:disable RSpec/VerifiedDoubles -- only the tracker protocol is used
      allow(replicator).to receive_messages(verification_state_tracker: tracker, calculate_checksum: 'abc123')
      allow(tracker).to receive(:verification_started!).and_return(true)

      expect(tracker).to receive(:track_checksum_attempt!).and_yield

      replicator.verify
    end
  end

  describe '#verification_state_tracker' do
    context 'on a Geo primary' do
      before do
        stub_primary_site
      end

      it 'returns model_record' do
        expect(replicator.verification_state_tracker).to eq(model_record)
      end
    end

    context 'on a Geo secondary' do
      before do
        stub_secondary_site
      end

      it 'returns registry' do
        registry = double('registry') # rubocop:disable RSpec/VerifiedDoubles -- the dummy replicator has no registry class
        allow(replicator).to receive(:registry).and_return(registry)

        expect(replicator.verification_state_tracker).to eq(registry)
      end
    end
  end

  describe '#mutable?' do
    where(:immutable) { [true, false] }

    with_them do
      it 'returns the opposite of immutable?' do
        allow(replicator).to receive(:immutable?).and_return(immutable)

        expect(replicator.mutable?).to eq(!immutable)
      end
    end
  end

  describe '#primary_verified_at' do
    context 'when the model record has a verified_at time' do
      it 'returns the verified_at time of the model record' do
        verified_at = 2.hours.ago

        allow(model_record).to receive(:verified_at).and_return(verified_at)

        expect(replicator.primary_verified_at).to eq(verified_at)
      end
    end

    context 'when the model record has no verified_at time' do
      it 'returns nil' do
        allow(model_record).to receive(:verified_at).and_return(nil)

        expect(replicator.primary_verified_at).to be_nil
      end
    end

    context 'when the model record does not respond to verified_at' do
      it 'returns nil' do
        allow(model_record).to receive(:verified_at).and_return(Time.current)
        allow(model_record).to receive(:respond_to?).and_call_original
        allow(model_record).to receive(:respond_to?).with(:verified_at).and_return(false)

        expect(replicator.primary_verified_at).to be_nil
      end
    end
  end

  describe '#primary_verification_succeeded?' do
    where(:verification_succeeded) { [true, false] }

    with_them do
      it 'returns whether the model record is verification_succeeded' do
        allow(model_record).to receive(:verification_succeeded?).and_return(verification_succeeded)

        expect(replicator.primary_verification_succeeded?).to be(verification_succeeded)
      end
    end
  end
end
