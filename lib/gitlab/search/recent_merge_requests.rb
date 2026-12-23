# frozen_string_literal: true

module Gitlab
  module Search
    class RecentMergeRequests < RecentItems
      extend ::Gitlab::Utils::Override

      private

      override :query_items_with_ilike
      def query_items_with_ilike(term, ids)
        items = super
        return items unless organization_id

        items.of_projects(Project.in_organization(organization_id))
      end

      def type
        MergeRequest
      end

      def finder
        MergeRequestsFinder
      end
    end
  end
end
