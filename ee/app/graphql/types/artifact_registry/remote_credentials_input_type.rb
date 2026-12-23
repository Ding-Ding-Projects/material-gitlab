# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class RemoteCredentialsInputType < BaseInputObject
      graphql_name 'ArtifactCentralRemoteCredentialsInput'
      description 'Upstream credentials for a remote Artifact Central repository. Write-only: no ' \
        'field returns them.'

      argument :username, GraphQL::Types::String,
        required: false,
        validates: { allow_null: false },
        experiment: { milestone: '19.4' },
        description: 'Username for the upstream. Maven, npm, and the container formats use it. ' \
          'Pair it with a password. For npm, send it instead of an auth token. Sending both returns ' \
          'an error.'

      argument :password, GraphQL::Types::String,
        required: false,
        validates: { allow_null: false },
        experiment: { milestone: '19.4' },
        description: 'Password for the upstream. Maven, npm, and the container formats use it. ' \
          'Pair it with a username. For npm, send it instead of an auth token. Sending both returns ' \
          'an error.'

      argument :auth_token, GraphQL::Types::String,
        required: false,
        validates: { allow_null: false },
        experiment: { milestone: '19.4' },
        description: 'Bearer token for the upstream. npm only. Send it instead of a username and ' \
          'password. Sending both returns an error.'
    end
  end
end
