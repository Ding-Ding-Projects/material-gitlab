# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Elastic::ChangeTrigger::Queue, feature_category: :global_search do
  include_context 'with a Siphon change stream'

  subject(:queue) { described_class.new(change_subscription) }

  describe '#read' do
    it 'groups the next rows by stream' do
      publish_changes(
        { stream: 'routes', row: { id: 1, source_id: 24, source_type: 'Namespace' } },
        { stream: 'namespaces', row: { id: 24 } },
        { stream: 'namespaces', row: { id: 25 } }
      )

      batch = queue.read(limit: 2)

      expect(batch.changes_count).to eq(2)
      expect(batch.rows).to eq(
        'routes' => [{ 'id' => 1, 'source_id' => 24, 'source_type' => 'Namespace' }],
        'namespaces' => [{ 'id' => 24 }]
      )
      expect(change_subscription).to have_received(:fetch).with(1, timeout: described_class::PULL_TIMEOUT).twice
    end

    it 'reads every row of a package' do
      publish_package({ stream: 'namespaces', row: { id: 24 } }, { stream: 'namespaces', row: { id: 25 } })

      batch = queue.read(limit: 1)

      expect(batch.changes_count).to eq(2)
      expect(batch.rows).to eq('namespaces' => [{ 'id' => 24 }, { 'id' => 25 }])
    end

    it 'returns an empty batch when nothing is pending' do
      expect(queue.read).to be_empty
    end

    it 'skips messages and rows that are not changes, and still counts them so they get acknowledged' do
      logger = instance_double(::Gitlab::Elasticsearch::Logger, warn: nil)
      allow(::Gitlab::Elasticsearch::Logger).to receive(:build).and_return(logger)
      publish_changes('not json', { stream: 'namespaces', row: { id: 23 } }.to_json)
      publish_package({ stream: 'namespaces' }, { stream: 'namespaces', row: { id: 24 } })

      batch = queue.read

      expect(batch.messages.size).to eq(3)
      expect(batch.changes_count).to eq(4)
      expect(batch.rows).to eq('namespaces' => [{ 'id' => 24 }])
      expect(logger).to have_received(:warn).with(
        'class_name' => described_class.name, 'message' => 'Skipping malformed Siphon change', data: 'not json'
      )
    end

    it 'retries a redelivered message alone' do
      publish_changes({ stream: 'namespaces', row: { id: 24 } }, { stream: 'namespaces', row: { id: 25 } })
      queue.read
      pass_ack_wait

      batch = queue.read

      expect(batch.messages.size).to eq(1)
      expect(batch.rows).to eq('namespaces' => [{ 'id' => 24 }])
      expect(batch.retried).to be(true)
    end

    context 'when a message keeps failing' do
      let(:logger) { instance_double(::Gitlab::Elasticsearch::Logger, error: nil) }
      let(:data) { [{ stream: 'namespaces', row: { id: 24 } }].to_json }

      before do
        allow(::Gitlab::Elasticsearch::Logger).to receive(:build).and_return(logger)
        allow(::Gitlab::ErrorTracking).to receive(:track_exception)
        publish_changes(data)
        described_class::MAX_DELIVERIES.times do
          queue.read
          pass_ack_wait
        end
      end

      it 'retries it through an hour of ack waits' do
        expect(described_class::MAX_DELIVERIES * ::Search::Elastic::ChangeTrigger::Stream::ACK_WAIT).to be >= 1.hour
        expect(logger).not_to have_received(:error)
      end

      it 'drops it, logging identifiers and a sample, and tracks the drop' do
        expect(queue.read).to be_empty
        expect(pending_changes).to eq(0)

        context = { stream_sequence: 1, num_delivered: described_class::MAX_DELIVERIES + 1, byte_size: data.bytesize }
        expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(described_class::DroppedError), context)
        expect(logger).to have_received(:error).with(
          context.merge(
            'class_name' => described_class.name,
            'message' => 'Dropping Siphon changes that kept failing',
            sample: data
          )
        )
      end

      it 'truncates the sample' do
        change_messages.first.data = [{ stream: 'namespaces', row: { id: 24, name: 'a' * 1_000 } }].to_json

        queue.read

        expect(logger).to have_received(:error).with(
          hash_including(sample: change_messages.first.data.truncate(described_class::SAMPLE_LENGTH))
        )
      end

      it 'goes on to read the changes behind it' do
        publish_changes({ stream: 'namespaces', row: { id: 25 } }, { stream: 'namespaces', row: { id: 26 } })

        batch = queue.read

        expect(batch.messages.size).to eq(2)
        expect(batch.rows).to eq('namespaces' => [{ 'id' => 25 }, { 'id' => 26 }])
        expect(pending_changes).to eq(2)
      end
    end
  end

  describe '#identifiers' do
    it 'leaves the stream sequence empty when the metadata has none' do
      message = Struct.new(:metadata).new(Struct.new(:sequence, :num_delivered).new(nil, 2))

      expect(queue.identifiers(message)).to eq(stream_sequence: nil, num_delivered: 2)
    end
  end

  describe '#remove' do
    it 'acknowledges what was read and leaves messages published since' do
      publish_changes({ stream: 'namespaces', row: { id: 24 } })
      batch = queue.read
      publish_changes({ stream: 'namespaces', row: { id: 25 } })

      queue.remove(batch)

      expect(pending_changes).to eq(1)
      expect(queue.read.rows).to eq('namespaces' => [{ 'id' => 25 }])
    end
  end
end
