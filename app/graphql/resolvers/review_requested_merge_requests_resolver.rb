# frozen_string_literal: true

module Resolvers
  class ReviewRequestedMergeRequestsResolver < UserMergeRequestsResolverBase
    type ::Types::MergeRequestType.connection_type, null: true
    accept_author
    accept_assignee

    def user_role
      :reviewer
    end

    def apply_lookahead(query)
      ::Gitlab::Organizations::Isolation.allow_query_scoping_for(super)
    end

    private

    def prepare_finder_params(args)
      super.merge(allow_query_scoping: true)
    end
  end
end
