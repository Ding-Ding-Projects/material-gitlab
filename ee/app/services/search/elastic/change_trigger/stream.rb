# frozen_string_literal: true

module Search
  module Elastic
    module ChangeTrigger
      # The JetStream stream Siphon's change_trigger consumer publishes to, and the durable consumer the drain reads
      # it with. Rails owns both, so the stream's limits are the backpressure: a full stream refuses new messages,
      # and Siphon keeps the backlog in its own stream. Work-queue retention deletes a message once it's acknowledged,
      # so the limits count only changes not yet drained.
      class Stream
        NAME = 'search_siphon_changes'
        # Siphon publishes to <subject_prefix>.<stream>, with a prefix such as search.siphon.changes.gprd.
        SUBJECTS = 'search.siphon.changes.>'
        DURABLE = 'search_siphon_change_trigger_drain'
        # In bytes rather than messages: a message holds up to 1,000 rows of a few dozen bytes each.
        MAX_BYTES = 1.gigabyte
        # Longer than the drain's run, so a batch it's still tracking isn't redelivered.
        ACK_WAIT = 2.minutes

        class << self
          def ensure!(client = ::Gitlab::Nats.client)
            new(client).ensure!
          end

          def subscribe(client = ::Gitlab::Nats.client)
            client.pull_subscribe(SUBJECTS, durable: DURABLE, stream: NAME)
          end

          def pending(client = ::Gitlab::Nats.client)
            client.consumer_info(NAME, DURABLE)&.num_pending.to_i
          end
        end

        def initialize(client)
          @client = client
        end

        # @note Corrects a stream whose limits drifted, and a durable consumer whose ack wait did, because
        #   Queue::MAX_DELIVERIES is sized from ACK_WAIT. JetStream can't change retention in place, so a stream
        #   created with other retention fails here until it's deleted.
        def ensure!
          info = client.stream_info(NAME)
          if info.nil?
            client.add_stream(stream_config)
          elsif !matches?(info.config)
            client.update_stream(stream_config)
          end

          consumer = client.consumer_info(NAME, DURABLE)
          return if consumer && consumer.config.ack_wait.to_i == ACK_WAIT.to_i

          client.add_consumer(NAME, consumer_config)
        end

        def stream_config
          {
            name: NAME,
            subjects: [SUBJECTS],
            retention: :workqueue,
            storage: :file,
            discard: :new,
            max_bytes: MAX_BYTES,
            max_age: 0, # No expiry: a change waits however long the drain is down, and the size limit backs it up
            num_replicas: ::Settings.nats.stream_replicas
          }
        end

        def consumer_config
          { durable_name: DURABLE, filter_subject: SUBJECTS, ack_policy: 'explicit', ack_wait: ACK_WAIT.to_i }
        end

        private

        attr_reader :client

        def matches?(config)
          desired = stream_config
          Array(config.subjects) == desired[:subjects] &&
            config.retention.to_s == desired[:retention].to_s &&
            config.discard.to_s == desired[:discard].to_s &&
            config.max_bytes.to_i == desired[:max_bytes] &&
            config.max_age.to_i == desired[:max_age] &&
            config.num_replicas.to_i == desired[:num_replicas]
        end
      end
    end
  end
end
