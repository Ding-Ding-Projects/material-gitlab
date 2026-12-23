# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      # The Prometheus server the database diagnostics read: the one in gitlab.yml
      # (gitlab_rails['prometheus_address'] on Linux package installations) or, when the caller allows it, the
      # one registered in Consul, in the order Service Ping uses. Unlike Service Ping, it reads a server found through
      # Consul over HTTP only: Consul gives no scheme, and a server that uses TLS can be set with https:// in
      # gitlab.yml.
      class PrometheusSource
        GITLAB_YML = 'gitlab_yml'
        CONSUL = 'consul'

        attr_reader :url, :kind

        # @note Consul lookups have their own 5 s connect and 10 s read timeouts, so only callers outside a web
        #   request, such as a Sidekiq job or a rake task, allow them.
        # @raise [Gitlab::Consul::Internal::Error] when the Consul lookup fails
        def self.find(consul_discovery:)
          if ::Gitlab::Prometheus::Internal.prometheus_enabled?
            url = ::Gitlab::Prometheus::Internal.uri.presence
            return url && new(url, GITLAB_YML)
          end

          return unless consul_discovery

          address = ::Gitlab::Consul::Internal.discover_prometheus_server_address(normalize_address: true)
          new("http://#{address}", CONSUL) if address
        rescue ::URI::Error
          raise ::Gitlab::Consul::Internal::Error, 'The Consul api_url is not a valid URL', cause: nil
        end

        def initialize(url, kind)
          @url = url
          @kind = kind
        end

        # @note The hostname names the node that read Prometheus, since gitlab.yml and Consul differ by node.
        def to_h
          { kind: kind, url: masked_url, hostname: Socket.gethostname }
        end

        private

        def masked_url
          ::Gitlab::UrlSanitizer.new(url).masked_url
        rescue ::Addressable::URI::InvalidURIError
          url.sub(%r{//.*@}m, '//*****:*****@')
        end
      end
    end
  end
end
