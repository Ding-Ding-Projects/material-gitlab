# frozen_string_literal: true

module Resolvers
  class AuthoredMergeRequestsResolver < UserMergeRequestsResolverBase
    type ::Types::MergeRequestType.connection_type, null: true
    accept_assignee
    accept_reviewer

    argument :include_assigned, GraphQL::Types::Boolean,
      required: false,
      default_value: false,
      description: "Include merge requests the user is assigned to."

    def user_role
      :author
    end

    def apply_lookahead(query)
      ::Gitlab::Organizations::Isolation.allow_query_scoping_for(super)
    end

    private

    # @note The finder scopes its merge request relations, so the includeAssigned UNION members it builds with
    #   to_sql are scoped too. apply_lookahead alone would miss them.
    def prepare_finder_params(args)
      super.merge(allow_query_scoping: true)
    end
  end
end
