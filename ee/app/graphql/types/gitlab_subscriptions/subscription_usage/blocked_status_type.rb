# frozen_string_literal: true

module Types
  module GitlabSubscriptions
    module SubscriptionUsage
      class BlockedStatusType < BaseObject
        graphql_name 'GitlabSubscriptionUsageBlockedStatus'
        description 'Describes whether a user is blocked from using GitLab Credits'

        authorize_granular_token parent_authorizes: :read_user

        authorize :read_user

        field :blocked, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates whether the user is blocked from using GitLab Credits.'

        field :cap_type, BlockedCapTypeEnum,
          null: true,
          description: 'Reason the user is blocked from using GitLab Credits. Null when not blocked.'
      end
    end
  end
end
