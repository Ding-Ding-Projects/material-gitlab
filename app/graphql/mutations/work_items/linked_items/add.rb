# frozen_string_literal: true

module Mutations
  module WorkItems
    module LinkedItems
      class Add < Base
        graphql_name 'WorkItemAddLinkedItems'
        description 'Add linked items to the work item.'

        argument :link_type, ::Types::WorkItems::RelatedLinkTypeEnum,
          required: false, description: 'Type of link. Defaults to `RELATED`.'
        argument :work_items_ids, [::Types::GlobalIDType[::WorkItem]],
          required: true,
          description: "Global IDs of the items to link. Maximum number of IDs you can provide: #{MAX_WORK_ITEMS}."

        authorize :create_work_item_link
        authorize_granular_token permissions: :create_work_item_link,
          boundaries: [
            { boundary_argument: :id, boundary: :resource_parent, boundary_type: :project },
            { boundary_argument: :id, boundary: :resource_parent, boundary_type: :group }
          ]

        private

        def update_links(work_item, params)
          gids = params.delete(:work_items_ids)
          check_rate_limit!(gids.size)
          work_items = begin
            GitlabSchema.parse_gids(gids, expected_type: ::WorkItem).map(&:find)
          rescue ActiveRecord::RecordNotFound => e
            raise Gitlab::Graphql::Errors::ArgumentError, e
          end

          ::WorkItems::RelatedWorkItemLinks::CreateService
            .new(work_item, current_user, { target_issuable: work_items, link_type: params[:link_type] })
            .execute
        end

        # @note Each work item counts once, so linking several work items in one request costs the same as
        #   linking them in separate requests.
        def check_rate_limit!(work_item_count)
          return unless ::Gitlab::ApplicationRateLimiter.throttled?(
            :work_item_link_create, scope: { user: current_user }, cost: work_item_count
          )

          raise ::RateLimitedService::RateLimitedError.new(
            key: :work_item_link_create, rate_limiter: ::Gitlab::ApplicationRateLimiter
          ), ::Gitlab::ApplicationRateLimiter.throttled_error_message
        end
      end
    end
  end
end
