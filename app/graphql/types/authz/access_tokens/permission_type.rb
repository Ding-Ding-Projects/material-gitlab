# frozen_string_literal: true

module Types
  module Authz
    module AccessTokens
      # rubocop:disable Graphql/AuthorizeTypes -- Authorization handled in the resolver
      class PermissionType < BaseObject
        graphql_name 'AccessTokenPermission'

        description 'Permission that belongs to a granular scope.'

        SCOPES = [:api, :read_api, :ai_workflows].freeze

        def self.authorization_scopes
          SCOPES
        end

        field :name,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Name of the permission.'

        field :description,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Description of the permission.'

        field :action,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Action of the permission.'

        field :resource,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Resource of the permission.'

        field :resource_name,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Display name of the resource.'

        field :resource_description, # rubocop: disable GraphQL/ExtractType -- no value for now
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Description of the resource.'

        field :category,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Permission category.'

        field :category_name,
          GraphQL::Types::String,
          null: false,
          scopes: SCOPES,
          description: 'Display name of the permission category.'

        field :boundaries,
          [Types::Authz::AccessTokens::BoundaryEnum],
          null: false,
          scopes: SCOPES,
          description: 'List of resource types that the permission can be applied to.'

        field :deprecated,
          GraphQL::Types::Boolean,
          null: false,
          method: :deprecated?,
          scopes: SCOPES,
          feature_category: :permissions,
          description: 'Indicates the permission is deprecated. A deprecated permission cannot be assigned.'

        field :replaced_by,
          [GraphQL::Types::String],
          null: false,
          scopes: SCOPES,
          feature_category: :permissions,
          description: 'Permissions that replace a deprecated permission. Empty for any other permission, ' \
            'and for a deprecated permission that can no longer be assigned.'
      end
      # rubocop:enable Graphql/AuthorizeTypes
    end
  end
end
