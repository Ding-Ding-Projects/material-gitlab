# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Elastic::ChangeTriggerCronWorker, feature_category: :global_search do
  include_context 'with a Siphon change stream'

  subject(:worker) { described_class.new }

  let(:cluster_reachable) { true }

  before do
    allow(Search::Elastic::Helper).to receive(:default).and_wrap_original do |original|
      original.call.tap { |helper| allow(helper).to receive(:ping?).and_return(cluster_reachable) }
    end
    stub_ee_application_setting(elasticsearch_indexing: true)
    allow(Gitlab::Nats).to receive(:configured?).and_return(true)
    allow(Search::Elastic::ChangeTrigger::Stream).to receive(:ensure!)
    allow(Search::Elastic::ChangeTrigger::Stream).to receive_messages(subscribe: change_subscription, pending: 0)
  end

  it_behaves_like 'an idempotent worker' do
    let_it_be(:group) { create(:group) }

    before do
      publish_changes({ stream: 'namespaces', row: { id: group.id } })
    end

    it 'tracks the group and acknowledges the change' do
      expect(Elastic::ProcessBookkeepingService).to receive(:track!).with(group).once

      perform_idempotent_work

      expect(pending_changes).to eq(0)
      expect(change_subscription).to have_received(:unsubscribe).twice
    end
  end

  describe '#perform' do
    using RSpec::Parameterized::TableSyntax

    let(:service) { instance_double(Search::Elastic::ChangeTrigger::DrainService) }

    def response(payload)
      ServiceResponse.success(payload: payload)
    end

    before do
      allow(Search::Elastic::ChangeTrigger::DrainService).to receive(:new).and_return(service)
    end

    it 'ensures the stream, drains batches until it is empty and logs the totals' do
      allow(service).to receive(:execute).and_return(
        response({ changes: 100, groups: 10, fan_out: 1, deleted: 0 }),
        response({ changes: 5, groups: 2, fan_out: 0, deleted: 1 }),
        response({})
      )
      allow(Search::Elastic::ChangeTrigger::Stream).to receive(:pending).and_return(3)

      expect(worker).to receive(:log_extra_metadata_on_done).with(:changes, 105)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:groups, 12)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:fan_out, 1)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:deleted, 1)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:pending, 3)

      worker.perform

      expect(Search::Elastic::ChangeTrigger::Stream).to have_received(:ensure!)
      expect(service).to have_received(:execute).exactly(3).times
      expect(change_subscription).to have_received(:unsubscribe)
    end

    it 'reports a failed unsubscribe without failing the run' do
      allow(service).to receive(:execute).and_return(response({}))
      allow(change_subscription).to receive(:unsubscribe).and_raise(NATS::IO::ConnectionClosedError)
      allow(Gitlab::ErrorTracking).to receive(:track_exception)

      expect { worker.perform }.not_to raise_error
      expect(Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(an_instance_of(NATS::IO::ConnectionClosedError))
    end

    it 'stops when it runs out of time' do
      allow(service).to receive(:execute).and_return(response({ changes: 100, groups: 0, fan_out: 0, deleted: 0 }))
      allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |limiter|
        allow(limiter).to receive(:over_time?).and_return(false, true)
      end

      worker.perform

      expect(service).to have_received(:execute).twice
    end

    where(:error) do
      [
        [NATS::JetStream::Error::NotFound.new({ description: 'stream not found' })],
        [Gitlab::Nats::Client::ConnectionError.new('NATS connection failed')]
      ]
    end

    with_them do
      it 'exits cleanly so the next run retries' do
        allow(Search::Elastic::ChangeTrigger::Stream).to receive(:subscribe).and_raise(error)

        expect(worker).to receive(:log_extra_metadata_on_done).with(:skipped, error.class.name)
        expect { worker.perform }.not_to raise_error
        expect(Search::Elastic::ChangeTrigger::DrainService).not_to have_received(:new)
      end
    end

    context 'when the cluster is unreachable' do
      let(:cluster_reachable) { false }

      it 'skips the run without reading changes' do
        expect(worker).to receive(:log_extra_metadata_on_done).with(:skipped, 'cluster_unreachable')

        worker.perform

        expect(Search::Elastic::ChangeTrigger::Stream).not_to have_received(:subscribe)
        expect(Search::Elastic::ChangeTrigger::DrainService).not_to have_received(:new)
      end
    end

    it 'does nothing when NATS is not configured' do
      allow(Gitlab::Nats).to receive(:configured?).and_return(false)

      worker.perform

      expect(Search::Elastic::ChangeTrigger::Stream).not_to have_received(:ensure!)
    end

    it 'does nothing when the feature flag is disabled' do
      stub_feature_flags(search_elastic_siphon_change_trigger: false)

      worker.perform

      expect(Search::Elastic::ChangeTrigger::Stream).not_to have_received(:ensure!)
    end

    it 'does nothing when indexing is disabled' do
      stub_ee_application_setting(elasticsearch_indexing: false)

      worker.perform

      expect(Search::Elastic::ChangeTrigger::Stream).not_to have_received(:ensure!)
    end
  end
end
