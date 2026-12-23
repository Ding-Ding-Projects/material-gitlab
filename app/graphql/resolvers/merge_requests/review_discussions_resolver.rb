# frozen_string_literal: true

module Resolvers
  module MergeRequests
    # The discussions one review touched: every discussion that holds a note
    # published in the review, each with all of its notes. Unlike
    # NoteableInterface#discussions, it loads only those discussions' notes
    # and not every note on the merge request.
    class ReviewDiscussionsResolver < BaseResolver
      MAX_DISCUSSIONS = ApplicationRecord::MAX_PLUCK

      type ::Types::Notes::DiscussionType.connection_type, null: false

      # this resolver may be calling gitaly as part of parsing notes that contain commit references
      calls_gitaly!

      argument :review_id, ::Types::GlobalIDType[::Review],
        required: true,
        prepare: ->(global_id, _ctx) { global_id.model_id },
        description: 'Global ID of the review. A review of another merge request returns no discussions.'

      def resolve(review_id:)
        review = object.reviews.find_by_id(review_id)
        return [] unless review

        # Two queries on purpose. With the ids as a subquery, the planner reads
        # every note on the merge request and filters afterwards. With the ids
        # as values, it reads only the notes of these discussions.
        discussion_ids = review.distinct_discussion_ids(limit: MAX_DISCUSSIONS)
        return [] if discussion_ids.empty?

        object.notes
          .with_discussion_ids(discussion_ids)
          .inc_relations_for_view(object)
          .discussions(object)
      end
    end
  end
end
