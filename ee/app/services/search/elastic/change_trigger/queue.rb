# frozen_string_literal: true

module Search
  module Elastic
    module ChangeTrigger
      # Reads what Siphon's change_trigger consumer publishes, each message an array of up to 1,000 changed rows:
      # [{"stream":"routes","row":{"id":1,"source_id":24,"source_type":"Namespace"}}]. A batch is acknowledged only once
      # it's tracked, so a failed one is redelivered. A row can repeat across messages; callers collapse repeats.
      class Queue
        # Messages, each of up to 1,000 rows. DrainService maps them to groups in slices.
        BATCH_SIZE = 10
        PULL_TIMEOUT = 2 # seconds
        # The stream never expires messages, so without a cap a message that always fails would come back forever. Each
        # redelivery waits at least ACK_WAIT, so dropping only past this many means an hour of failures, long enough for
        # cluster trouble a ping misses (a red index, rejected requests) to clear, however long the message had waited.
        MAX_DELIVERIES = (1.hour / Stream::ACK_WAIT).to_i
        SAMPLE_LENGTH = 200

        DroppedError = Class.new(StandardError)

        Batch = Struct.new(:rows, :messages, :changes_count, :retried, keyword_init: true) do
          def empty?
            messages.empty?
          end
        end

        def initialize(subscription)
          @subscription = subscription
        end

        # @note JetStream redelivers before it delivers anything new, so a redelivered first message means a batch
        #   failed. It's retried alone, so one bad message can't keep failing the healthy ones fetched with it.
        #   Messages past MAX_DELIVERIES are dropped and reading goes on, so they don't end the drain early.
        def read(limit: BATCH_SIZE)
          messages = []
          loop do
            stuck, messages = fetch_next(limit).partition { |message| stuck?(message) }
            stuck.each { |message| drop(message) }
            break if messages.any? || stuck.empty?
          end

          changes = messages.flat_map { |message| parse(message.data) }
          rows = changes.compact
            .group_by { |change| change['stream'] }
            .transform_values { |valid| valid.map { |change| change['row'] } }

          retried = messages.one? && redelivered?(messages.first)
          Batch.new(rows: rows, messages: messages, changes_count: changes.size, retried: retried)
        end

        def remove(batch)
          batch.messages.each(&:ack)
        end

        # @note Error reports carry these so the failures of one message can be grouped and linked to its drop.
        def identifiers(message)
          { stream_sequence: message.metadata.sequence&.stream, num_delivered: message.metadata.num_delivered }
        end

        private

        attr_reader :subscription

        def fetch_next(limit)
          messages = fetch(1)
          return messages if limit <= 1 || messages.empty? || redelivered?(messages.first)

          messages + fetch(limit - 1)
        end

        def fetch(limit)
          Array(subscription.fetch(limit, timeout: PULL_TIMEOUT))
        rescue ::NATS::Timeout
          []
        end

        def redelivered?(message)
          message.metadata.num_delivered > 1
        end

        def stuck?(message)
          message.metadata.num_delivered > MAX_DELIVERIES
        end

        # @note Logs identifiers and a short sample rather than the whole message, which can be up to the 1 MB NATS
        #   payload limit, and tracks the drop so lost changes can alert.
        def drop(message)
          error = DroppedError.new('Dropping Siphon changes that kept failing')
          context = identifiers(message).merge(byte_size: message.data.to_s.bytesize)

          ::Gitlab::ErrorTracking.track_exception(error, context)
          logger.error(
            context.merge(
              ::Labkit::Fields::CLASS_NAME => self.class.name,
              ::Labkit::Fields::LOG_MESSAGE => error.message,
              sample: message.data.to_s.truncate(SAMPLE_LENGTH)
            )
          )
          message.term
        end

        # @note Malformed changes are acknowledged with their batch rather than retried, so they can't block the
        #   stream.
        def parse(data)
          changes = begin
            ::Gitlab::Json::SafeParser.parse(data)
          rescue JSON::ParserError
            nil
          end
          return [skip_malformed(data)] unless changes.is_a?(Array)

          changes.map { |change| change?(change) ? change : skip_malformed(change) }
        end

        def change?(change)
          change.is_a?(Hash) && change['stream'].is_a?(String) && change['row'].is_a?(Hash)
        end

        def skip_malformed(data)
          logger.warn(
            ::Labkit::Fields::CLASS_NAME => self.class.name,
            ::Labkit::Fields::LOG_MESSAGE => 'Skipping malformed Siphon change',
            data: data.to_s.truncate(SAMPLE_LENGTH)
          )
          nil
        end

        def logger
          ::Gitlab::Elasticsearch::Logger.build
        end
      end
    end
  end
end
