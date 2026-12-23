# frozen_string_literal: true

require 'faraday'

module ArtifactRegistry
  module ContractResources
    # HTTP client calls for the Artifact Registry repositories endpoint.
    #
    # TODO: Replace with a direct call to ArtifactRegistry::Client once it is
    # implemented in the Rails monolith. This Faraday implementation is a PoC
    # placeholder modelled from the S17 management API spec.
    module Repositories
      def self.list(slug:, base_url:)
        Faraday.new(url: base_url) do |conn|
          conn.headers['Accept'] = 'application/json'
        end.get("/api/v1/#{slug}/repositories", limit: 20)
      end
    end
  end
end
