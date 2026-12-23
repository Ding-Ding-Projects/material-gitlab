# frozen_string_literal: true

require 'grpc'
require 'gitlab/duo_workflow_service'

module Ai
  module DuoWorkflow
    module DuoWorkflowService
      # Process-wide cache of gRPC stubs, one per destination. A stub owns a gRPC channel, so
      # building one per request pays a new TLS handshake and leaves the channel to the GC.
      # gRPC stubs are thread-safe and multiplex requests over HTTP/2, so sharing one is safe.
      class StubCache
        MUTEX = Mutex.new
        private_constant :MUTEX
        CHANNEL_ARGS = {
          'grpc.keepalive_time_ms' => 60_000,
          'grpc.keepalive_timeout_ms' => 20_000,
          'grpc.keepalive_permit_without_calls' => 1,
          'grpc.max_reconnect_backoff_ms' => 5_000
        }.freeze
        @entries = {}

        class << self
          def fetch(url:, secure:)
            secure = !!secure
            key = [url, secure]
            ca_bundle = secure ? ::Gitlab::X509::Certificate.ca_certs_bundle.to_s : nil

            MUTEX.synchronize do
              entry = @entries[key]
              next entry[:stub] if entry && entry[:ca_bundle] == ca_bundle

              stub = ::DuoWorkflowService::DuoWorkflow::Stub.new(
                url,
                credentials(secure, ca_bundle),
                channel_args: CHANNEL_ARGS
              )
              @entries[key] = { ca_bundle: ca_bundle, stub: stub }
              stub
            end
          end

          # @note Drops references so the GC finalizer closes the channels, because grpc-ruby has
          #   no public close that is safe to call on a stub other threads may still be using.
          def reset!
            MUTEX.synchronize { @entries.clear }
          end

          private

          def credentials(secure, ca_bundle)
            return :this_channel_is_insecure unless secure

            GRPC::Core::ChannelCredentials.new(ca_bundle)
          end
        end
      end
    end
  end
end
