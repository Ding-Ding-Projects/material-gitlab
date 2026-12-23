# frozen_string_literal: true

# A stand-in for the NATS stream Siphon's change_trigger consumer publishes to. A fetch hands out the messages not yet
# acknowledged or in flight, and raises NATS::Timeout when there are none, as a real pull subscription does.
RSpec.shared_context 'with a Siphon change stream' do
  let(:change_messages) { [] }
  let(:change_subscription) do
    # nats-pure mixes `fetch` into the subscription at runtime, so a verified double can't be used.
    double('NATS pull subscription', unsubscribe: nil) # rubocop:disable RSpec/VerifiedDoubles -- see above
  end

  before do
    allow(change_subscription).to receive(:fetch) do |limit, **|
      available = change_messages.reject { |message| message.acked || message.in_flight }
      raise NATS::Timeout if available.empty?

      available.first(limit).each do |message|
        message.in_flight = true
        message.num_delivered += 1
      end
    end
  end

  def message_class
    @message_class ||= Struct.new(:data, :acked, :num_delivered, :in_flight, :stream_sequence) do
      def ack
        self.acked = true
      end
      alias_method :term, :ack

      def metadata
        self
      end

      def sequence
        Struct.new(:stream).new(stream_sequence)
      end
    end
  end

  # @note Each change becomes a package of its own; a String is published as is.
  def publish_changes(*changes)
    changes.each do |change|
      data = change.is_a?(String) ? change : [change].to_json
      change_messages << message_class.new(data, false, 0, false, change_messages.size + 1)
    end
  end

  def publish_package(*changes)
    change_messages << message_class.new(changes.to_json, false, 0, false, change_messages.size + 1)
  end

  # @note Makes fetched messages that weren't acknowledged available again, as when the consumer's ack wait passes.
  def pass_ack_wait
    change_messages.each { |message| message.in_flight = false }
  end

  def pending_changes
    change_messages.count { |message| !message.acked }
  end
end
