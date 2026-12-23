# frozen_string_literal: true

# This should be included on any Replicator which implements verification.
#
# Expected let variables:
#
# - primary
# - secondary
# - model_record
# - replicator
#

RSpec.shared_examples 'a counter of succeeded available verifiables' do |count_method|
  specify do
    verifiable.verification_started!
    verifiable.verification_succeeded_with_checksum!('some checksum', Time.current)

    expect(described_class.send(count_method)).to eq(1)
  end

  it 'excludes other verification states' do
    verifiable.verification_started!

    expect(described_class.send(count_method)).to eq(0)

    verifiable.verification_failed_with_message!('some error message')

    expect(described_class.send(count_method)).to eq(0)

    verifiable.verification_pending!

    expect(described_class.send(count_method)).to eq(0)
  end
end

RSpec.shared_examples 'a counter of failed available verifiables' do |count_method|
  specify do
    verifiable.verification_started!
    verifiable.verification_failed_with_message!('some error message')

    # This bypasses the registry state attribute to :synced again
    # since available_verifiables return synced registries
    # and we need that state to count it properly.
    verifiable.update_attribute(:state, 2) if count_method == :verification_failed_count

    expect(described_class.send(count_method)).to eq(1)
  end

  it 'excludes other verification states' do
    verifiable.verification_started!

    expect(described_class.send(count_method)).to eq(0)

    verifiable.verification_succeeded_with_checksum!('foo', Time.current)

    expect(described_class.send(count_method)).to eq(0)

    verifiable.verification_pending!

    expect(described_class.send(count_method)).to eq(0)
  end
end

RSpec.shared_examples 'a verifiable replicator' do
  include EE::GeoHelpers

  describe '.checksummed_count' do
    before do
      stub_primary_node
    end

    context 'when verification is enabled' do
      let(:verifiable) { model_record }

      before do
        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside of a transaction.
        stub_batch_counter_transaction_open_check

        allow(described_class).to receive(:verification_enabled?).and_return(true)
      end

      it_behaves_like 'a counter of succeeded available verifiables', :checksummed_count

      context 'when there are no records' do
        it 'returns 0' do
          allow(described_class).to receive(:model_max_primary_key).and_return(nil)

          expect(described_class.checksummed_count).to eq(0)
        end
      end
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.checksummed_count).to be_nil
      end
    end
  end

  describe '.verified_count' do
    context 'when verification is enabled' do
      let(:verifiable) { replicator.registry }

      before do
        model_record.save!

        allow(described_class).to receive(:verification_enabled?).and_return(true)

        # Verification on the secondary requires a synced registry
        verifiable.start
        verifiable.synced!

        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside of a transaction.
        stub_batch_counter_transaction_open_check
      end

      it_behaves_like 'a counter of succeeded available verifiables', :verified_count
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.verified_count).to be_nil
      end
    end
  end

  describe '.checksum_failed_count' do
    before do
      stub_primary_node
    end

    context 'when verification is enabled' do
      let(:verifiable) { model_record }

      before do
        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside of a transaction.
        stub_batch_counter_transaction_open_check
      end

      it_behaves_like 'a counter of failed available verifiables', :checksum_failed_count

      context 'when there are no records' do
        it 'returns 0' do
          allow(described_class).to receive(:model_max_primary_key).and_return(nil)

          expect(described_class.checksum_failed_count).to eq(0)
        end
      end
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.checksum_failed_count).to be_nil
      end
    end
  end

  describe '.verification_failed_count' do
    context 'when verification is enabled' do
      let(:verifiable) { replicator.registry }

      before do
        model_record.save!

        allow(described_class).to receive(:verification_enabled?).and_return(true)

        # Verification on the secondary requires a synced registry
        verifiable.start
        verifiable.synced!

        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside of a transaction.
        stub_batch_counter_transaction_open_check
      end

      it_behaves_like 'a counter of failed available verifiables', :verification_failed_count
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.verification_failed_count).to be_nil
      end
    end
  end

  describe '.verification_total_count' do
    context 'when verification is enabled' do
      let(:verifiable) { replicator.registry }

      before do
        model_record.save!

        allow(described_class).to receive(:verification_enabled?).and_return(true)

        # Verification on the secondary requires a synced registry
        verifiable.start
        verifiable.synced!

        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside of a transaction.
        stub_batch_counter_transaction_open_check
      end

      context 'when the verification_state is disabled' do
        specify do
          verifiable.verification_disabled!

          expect(described_class.verification_total_count).to eq(0)
        end
      end

      context 'when the verification_state is not disabled' do
        specify do
          verifiable.verification_started!

          expect(described_class.verification_total_count).to eq(1)
        end
      end
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.verification_total_count).to be_nil
      end
    end
  end

  describe '.checksum_total_count' do
    context 'when verification is enabled' do
      before do
        model_record.verification_started!
        model_record.save!

        allow(described_class).to receive(:verification_enabled?).and_return(true)

        # We disable the transaction_open? check because Gitlab::Database::BatchCounter.batch_count
        # is not allowed within a transaction but all RSpec tests run inside a transaction.
        stub_batch_counter_transaction_open_check
      end

      it 'returns the number of records' do
        expect(described_class.checksum_total_count).to eq(1)
      end

      context 'when there are no records' do
        before do
          model_record.delete
        end

        it 'returns 0' do
          expect(described_class.checksum_total_count).to eq(0)
        end
      end
    end

    context 'when verification is disabled' do
      it 'returns nil' do
        allow(described_class).to receive(:verification_enabled?).and_return(false)

        expect(described_class.checksum_total_count).to be_nil
      end
    end
  end

  describe '.primary_total_count' do
    before do
      # BatchCounter is not allowed within a transaction, but all RSpec tests
      # run inside a transaction.
      stub_batch_counter_transaction_open_check
    end

    it 'passes the unscoped primary-key MAX to model_batch_count as the finish bound' do
      # Persist a record so the unscoped MAX is a real, non-nil value. This
      # proves the override avoids BatchCounter's internal scoped MAX, which is
      # a sequential scan on large or joined available_replicables relations.
      # Correctness of the returned count is covered by the shared example in
      # replicator_shared_examples.rb.
      # See https://gitlab.com/gitlab-org/gitlab/-/issues/598940.
      model_record.save!

      expect(described_class).to receive(:model_batch_count)
        .with(anything, hash_including(max_key: described_class.send(:model_max_primary_key)))
        .and_call_original

      described_class.primary_total_count
    end

    context 'when there are no records' do
      it 'returns 0' do
        allow(described_class).to receive(:model_max_primary_key).and_return(nil)

        expect(described_class.primary_total_count).to eq(0)
      end
    end
  end

  describe '.reverify_batch!' do
    # Runs the real SQL (stubbed in ee/spec/models/concerns/geo/verifiable_replicator_spec.rb).
    # An unqualified column raises PG::AmbiguousColumn when the model table and its state table
    # share a column name.
    it 'runs the reverification query on a primary site' do
      stub_current_geo_node(primary)

      expect(described_class.reverify_batch!).to eq(0)
    end
  end

  describe '.replicator_batch_to_verify' do
    it 'returns usable Replicator instances' do
      model_record.save!

      expect(described_class).to receive(:model_record_id_batch_to_verify).and_return([model_record.id])

      first_result = described_class.replicator_batch_to_verify.first

      expect(first_result.class).to eq(described_class)
      expect(first_result.model_record_id).to eq(model_record.id)
    end
  end

  describe '#verify_async' do
    def find_as_running_worker(record)
      record.class.find(record.id).tap(&:verification_state)
    end

    before do
      model_record.save!
    end

    context 'on a Geo secondary' do
      let(:secondary_replicator) { described_class.new(model_record_id: model_record.id) }
      let(:registry) { secondary_replicator.registry }

      before do
        stub_secondary_node
        registry.start
        registry.synced!
      end

      it 'sends a checksum that is still running back to pending' do
        registry.verification_started!
        running_verification = find_as_running_worker(registry)
        calculation_started_at = Time.current

        travel(1.second) { secondary_replicator.verify_async }
        running_verification.verification_succeeded_with_checksum!('stale', calculation_started_at)

        expect(registry.reset).to be_verification_pending
      end

      it 'marks the registry pending when the model record is removed' do
        allow(described_class.model).to receive(:find).and_raise(ActiveRecord::RecordNotFound)

        secondary_replicator.verify_async

        expect(registry.reset).to be_verification_pending
      end
    end

    context 'on a Geo primary' do
      before do
        stub_primary_node
      end

      it 'calls verification_pending!' do
        expect(model_record).to receive(:verification_pending!)

        replicator.verify_async
      end

      it 'does not reload the state of a record that was just created' do
        created_record = model_record.class.find(model_record.id)
        expect(created_record.verification_state_object).not_to receive(:reset)

        created_record.replicator.verify_async(created: true)

        expect(created_record).to be_verification_pending
      end

      context 'when the record was saved before' do
        before do
          model_record.reset
        end

        it 'sends a checksum that is still running back to pending' do
          model_record.verification_started!
          running_verification = find_as_running_worker(model_record)
          calculation_started_at = Time.current

          travel(1.second) { replicator.verify_async }
          running_verification.verification_succeeded_with_checksum!('stale', calculation_started_at)

          expect(model_record.class.find(model_record.id)).to be_verification_pending
        end

        it 'sends a running checksum back to pending when the state is already pending' do
          model_record.verification_started!
          running_verification = find_as_running_worker(model_record)
          calculation_started_at = Time.current
          model_record.class.find(model_record.id).verification_pending!

          travel(1.second) { replicator.verify_async }
          running_verification.verification_succeeded_with_checksum!('stale', calculation_started_at)

          expect(model_record.class.find(model_record.id)).to be_verification_pending
        end

        it 'marks the record pending when a checksum finished after the state was loaded' do
          model_record.verification_pending!
          other_worker = model_record.class.find(model_record.id)
          other_worker.verification_started!
          other_worker.verification_succeeded_with_checksum!('stale', Time.current)

          replicator.verify_async

          expect(model_record.class.find(model_record.id)).to be_verification_pending
        end

        it 'does not reload the model record' do
          allow(model_record).to receive(:reset).and_raise('the model record must not be reloaded')
          allow(model_record).to receive(:reload).and_raise('the model record must not be reloaded')

          replicator.verify_async

          expect(model_record).to be_verification_pending
        end

        it 'does not raise when its state was removed' do
          model_record.verification_pending!
          model_record.class.verification_state_table_class
            .where(model_record.class.verification_state_model_key => model_record.id).delete_all

          expect { replicator.verify_async }.not_to raise_error
        end
      end
    end
  end

  describe '#geo_handle_after_checksum_succeeded' do
    context 'on a Geo primary' do
      before do
        stub_primary_node
      end

      it 'creates checksum_succeeded event' do
        model_record

        expect { replicator.geo_handle_after_checksum_succeeded }.to change { ::Geo::Event.count }.by(1)
        expect(::Geo::Event.last.event_name).to eq 'checksum_succeeded'
      end

      it 'is called on verification success' do
        model_record.verification_started

        expect { model_record.verification_succeeded_with_checksum!('abc123', Time.current) }.to change { ::Geo::Event.count }.by(1)
        expect(::Geo::Event.last.event_name).to eq 'checksum_succeeded'
      end

      context 'when replication feature flag is disabled' do
        before do
          stub_feature_flags("geo_#{replicator.replicable_name}_replication": false)
        end

        it 'does not publish' do
          expect do
            replicator.geo_handle_after_checksum_succeeded
          end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
        end
      end
    end

    context 'on a Geo secondary' do
      before do
        stub_current_geo_node(secondary)
      end

      it 'does not create an event' do
        expect do
          replicator.geo_handle_after_checksum_succeeded
        end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
      end
    end
  end

  describe '#consume_event_checksum_succeeded' do
    context 'with a persisted model_record' do
      before do
        model_record.save!
      end

      context 'on a Geo primary' do
        before do
          stub_primary_node
        end

        it 'does nothing' do
          expect(replicator).not_to receive(:registry)

          replicator.consume_event_checksum_succeeded
        end
      end

      context 'on a Geo secondary' do
        before do
          stub_current_geo_node(secondary)
        end

        context 'with a persisted registry' do
          let(:registry) { replicator.registry }

          before do
            registry.save!
          end

          context 'with a registry which is verified' do
            it 'sets state to verification_pending' do
              registry.verification_started
              registry.verification_succeeded_with_checksum!('foo', Time.current)

              expect do
                replicator.consume_event_checksum_succeeded
              end.to change { registry.reload.verification_state }
                .from(verification_state_value(:verification_succeeded))
                .to(verification_state_value(:verification_pending))
            end
          end

          context 'with a registry which is pending verification' do
            it 'does not change state from verification_pending' do
              registry.save!

              expect do
                replicator.consume_event_checksum_succeeded
              end.not_to change { registry.reload.verification_state }
                .from(verification_state_value(:verification_pending))
            end
          end
        end

        context 'with an unpersisted registry' do
          it 'does not persist the registry' do
            replicator.consume_event_checksum_succeeded

            expect(replicator.registry.persisted?).to be_falsey
          end
        end
      end
    end
  end

  describe '#ok_to_skip_download?' do
    subject(:ok_to_skip_download?) { replicator.ok_to_skip_download? }

    # The skip guards below only use `described_class`, and `replicator` is first used after them,
    # so skipped contexts do not build the (possibly expensive) model record.
    context 'when the registry is brand new' do
      context 'when the model is immutable' do
        before do
          skip 'this context does not apply to mutable models' unless described_class.new.immutable?
        end

        context 'when the resource already exists on this site' do
          context 'when verification is enabled for this model' do
            before do
              unless described_class.verification_enabled?
                skip 'this context does not apply to models that are not verified'
              end

              allow(replicator).to receive(:resource_exists?).and_return(true)
            end

            context 'when the resource is in verifiables' do
              before do
                allow(model_record).to receive(:in_verifiables?).and_return(true)
              end

              it { is_expected.to be_truthy }
            end

            context 'when the resource is not in verifiables' do
              before do
                allow(model_record).to receive(:in_verifiables?).and_return(false)
              end

              it { is_expected.to be_falsey }
            end
          end

          context 'when verification is disabled for this model' do
            before do
              skip 'this context does not apply to models that are verified' if described_class.verification_enabled?

              allow(replicator).to receive(:resource_exists?).and_return(true)
            end

            it { is_expected.to be_falsey }
          end
        end

        context 'when the resource does not exist on this site' do
          before do
            allow(replicator).to receive(:resource_exists?).and_return(false)
          end

          it { is_expected.to be_falsey }
        end
      end

      context 'when the model is mutable' do
        before do
          skip 'this context does not apply to immutable models' if described_class.new.immutable?
        end

        it { is_expected.to be_falsey }
      end
    end

    context 'when the registry is not brand new (sync or verification has been attempted before)' do
      before do
        model_record.save!
        replicator.registry.start
        replicator.registry.synced!
        replicator.registry.pending!
      end

      it { is_expected.to be_falsey }
    end
  end

  describe 'integration tests' do
    before do
      model_record.save!
    end

    context 'on a primary' do
      before do
        stub_current_geo_node(primary)
        allow(Gitlab::Geo).to receive(:verification_concurrency_limit).and_return(20)
      end

      describe 'background backfill' do
        it 'verifies model records' do
          model_record.verification_pending!

          expect do
            Geo::VerificationBatchWorker.new.perform(replicator.replicable_name)
          end.to change { model_record.reload.verification_succeeded? }.from(false).to(true)
        end
      end
    end

    context 'on a secondary' do
      before do
        # Set the primary checksum
        replicator.verify

        stub_current_geo_node(secondary)
        allow(Gitlab::Geo).to receive(:verification_concurrency_limit).and_return(20)
      end

      describe 'background backfill' do
        it 'verifies registries' do
          registry = replicator.registry
          registry.start
          registry.synced!

          expect do
            Geo::VerificationBatchWorker.new.perform(replicator.replicable_name)
          end.to change { registry.reload.verification_succeeded? }.from(false).to(true)
        end
      end
    end
  end

  def verification_state_value(state_name)
    model_record.class.verification_state_value(state_name)
  end
end
