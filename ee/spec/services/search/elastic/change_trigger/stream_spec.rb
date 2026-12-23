# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Elastic::ChangeTrigger::Stream, feature_category: :global_search do
  let(:client) { instance_double(Gitlab::Nats::Client, add_stream: nil, update_stream: nil, add_consumer: nil) }
  let(:stream) { described_class.new(client) }
  let(:desired) { stream.stream_config }

  def stream_info(**overrides)
    fields = %i[subjects retention discard max_bytes max_age num_replicas]
    config = Struct.new(*fields, keyword_init: true)
    Struct.new(:config).new(config.new(**desired.slice(*fields), **overrides))
  end

  # @note nats-pure reports ack_wait in seconds, the unit consumer_config uses.
  def consumer_info(ack_wait: described_class::ACK_WAIT.to_i)
    Struct.new(:config).new(Struct.new(:ack_wait).new(ack_wait))
  end

  describe '.ensure!' do
    it 'ensures the stream on the given client' do
      allow(client).to receive_messages(stream_info: nil, consumer_info: nil)

      described_class.ensure!(client)

      expect(client).to have_received(:add_stream).with(desired)
    end
  end

  describe '#ensure!' do
    it 'creates the stream and the durable consumer when they are missing' do
      allow(client).to receive_messages(stream_info: nil, consumer_info: nil)

      stream.ensure!

      expect(client).to have_received(:add_stream).with(hash_including(
        name: 'search_siphon_changes', subjects: ['search.siphon.changes.>'], retention: :workqueue, discard: :new,
        max_bytes: described_class::MAX_BYTES, max_age: 0
      ))
      expect(client).to have_received(:add_consumer).with('search_siphon_changes', hash_including(
        durable_name: described_class::DURABLE, ack_policy: 'explicit', ack_wait: 120
      ))
    end

    it 'leaves a matching stream and consumer alone' do
      allow(client).to receive_messages(stream_info: stream_info, consumer_info: consumer_info)

      stream.ensure!

      expect(client).not_to have_received(:add_stream)
      expect(client).not_to have_received(:update_stream)
      expect(client).not_to have_received(:add_consumer)
    end

    it 'updates a durable consumer whose ack wait differs, since the drop cap is sized from it' do
      allow(client).to receive_messages(stream_info: stream_info, consumer_info: consumer_info(ack_wait: 30))

      stream.ensure!

      expect(client).to have_received(:add_consumer).with('search_siphon_changes', stream.consumer_config)
    end

    where(:drift) do
      [
        [{ discard: 'old' }],
        [{ max_age: 10.days.to_i * 1_000_000_000 }],
        [{ retention: 'limits' }]
      ]
    end

    with_them do
      it 'corrects a stream whose config drifted' do
        allow(client).to receive_messages(stream_info: stream_info(**drift), consumer_info: consumer_info)

        stream.ensure!

        expect(client).to have_received(:update_stream).with(desired)
      end
    end
  end

  describe '.subscribe' do
    it 'binds the durable consumer' do
      allow(client).to receive(:pull_subscribe)

      described_class.subscribe(client)

      expect(client).to have_received(:pull_subscribe)
        .with('search.siphon.changes.>', durable: described_class::DURABLE, stream: described_class::NAME)
    end
  end

  describe '.pending' do
    it 'reports what the durable consumer has not delivered yet' do
      allow(client).to receive(:consumer_info).and_return(Struct.new(:num_pending).new(7))

      expect(described_class.pending(client)).to eq(7)
    end

    it 'reports nothing pending before the durable consumer exists' do
      allow(client).to receive(:consumer_info).and_return(nil)

      expect(described_class.pending(client)).to eq(0)
    end
  end

  describe '#stream_config' do
    it 'replicates the stream as the NATS settings ask' do
      stub_config(nats: { stream_replicas: 3 })

      expect(stream.stream_config).to include(num_replicas: 3)
    end
  end
end
