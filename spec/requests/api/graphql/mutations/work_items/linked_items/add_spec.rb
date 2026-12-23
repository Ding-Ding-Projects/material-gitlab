# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "Add linked items to a work item", feature_category: :portfolio_management do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:reporter) { create(:user, reporter_of: group) }
  let_it_be(:project_work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:related1) { create(:work_item, project: project) }
  let_it_be(:related2) { create(:work_item, project: project) }

  let(:mutation_response) { graphql_mutation_response(:work_item_add_linked_items) }
  let(:mutation) { graphql_mutation(:workItemAddLinkedItems, input, fields) }

  let(:work_item) { project_work_item }
  let(:ids_to_link) { [related1.to_global_id.to_s, related2.to_global_id.to_s] }
  let(:input) { { 'id' => work_item.to_global_id.to_s, 'workItemsIds' => ids_to_link } }

  let(:fields) do
    <<~FIELDS
      workItem {
        id
        widgets {
          type
          ... on WorkItemWidgetLinkedItems {
            linkedItems {
              edges {
                node {
                  linkType
                  workItem {
                    id
                  }
                }
              }
            }
          }
        }
      }
      errors
      message
    FIELDS
  end

  context 'when the user is not allowed to read the work item' do
    let(:current_user) { create(:user) }

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  # Anyone can read work items in a public project, but only members can link them.
  context 'when the user can read the work item but cannot link it' do
    let_it_be(:public_work_item) { create(:work_item, project: create(:project, :public)) }

    let(:current_user) { create(:user) }
    let(:input) { { 'id' => public_work_item.to_global_id.to_s, 'workItemsIds' => [related1.to_global_id.to_s] } }

    it 'returns a top-level access error and links nothing', :aggregate_failures do
      expect { post_graphql_mutation(mutation, current_user: current_user) }
        .not_to change { WorkItems::RelatedWorkItemLink.count }

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  context 'when user has permissions to read the work item' do
    let(:current_user) { reporter }

    it 'links the work items' do
      expect do
        post_graphql_mutation(mutation, current_user: current_user)
      end.to change { WorkItems::RelatedWorkItemLink.count }.by(2)

      expect(response).to have_gitlab_http_status(:success)
      expect(mutation_response['workItem']).to include('id' => work_item.to_global_id.to_s)
      expect(mutation_response['message']).to eq("Successfully linked ID(s): #{related1.id} and #{related2.id}.")
      expect(mutation_response['workItem']['widgets']).to include(
        {
          'linkedItems' => { 'edges' => match_array([
            { 'node' => { 'linkType' => 'relates_to', 'workItem' => { 'id' => related1.to_global_id.to_s } } },
            { 'node' => { 'linkType' => 'relates_to', 'workItem' => { 'id' => related2.to_global_id.to_s } } }
          ]) },
          'type' => 'LINKED_ITEMS'
        }
      )
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', :create_work_item_link do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
    end

    context 'with the work item link rate limit' do
      it_behaves_like 'rate limited endpoint', rate_limit_key: :work_item_link_create, graphql: true do
        let_it_be(:other_reporter) { create(:user, reporter_of: group) }

        def request
          post_graphql_mutation(mutation, current_user: current_user)
        end

        def request_with_second_scope
          post_graphql_mutation(mutation, current_user: other_reporter)
        end
      end

      context 'when linking more work items than the limit allows', :clean_gitlab_redis_rate_limiting do
        before do
          stub_application_setting(work_item_link_create_limit: 1)
        end

        it 'counts each work item and links none', :aggregate_failures do
          expect { post_graphql_mutation(mutation, current_user: current_user) }
            .not_to change { WorkItems::RelatedWorkItemLink.count }

          expect_graphql_errors_to_include(::Gitlab::ApplicationRateLimiter.throttled_error_message)
        end

        it 'links the work items when the work_item_link_create_rate_limit flag is disabled' do
          stub_feature_flags(work_item_link_create_rate_limit: false)

          expect { post_graphql_mutation(mutation, current_user: current_user) }
            .to change { WorkItems::RelatedWorkItemLink.count }.by(2)
        end
      end

      context 'when the user can view a work item but not link from it', :clean_gitlab_redis_rate_limiting do
        # Anyone can view a work item in a public project, but linking from it needs membership.
        let_it_be(:public_work_item) { create(:work_item, :issue, project: create(:project, :public)) }

        before do
          stub_application_setting(work_item_link_create_limit: 1)
        end

        def link_mutation(source_work_item)
          graphql_mutation(:workItemAddLinkedItems,
            { 'id' => source_work_item.to_gid.to_s, 'workItemsIds' => [related1.to_gid.to_s] }, 'errors')
        end

        it 'does not count a request denied by authorization against the limit', :aggregate_failures do
          expect { post_graphql_mutation(link_mutation(public_work_item), current_user: current_user) }
            .not_to change { WorkItems::RelatedWorkItemLink.count }

          expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)

          expect { post_graphql_mutation(link_mutation(project_work_item), current_user: current_user) }
            .to change { WorkItems::RelatedWorkItemLink.count }.by(1)
        end
      end
    end

    context 'when linking a work item fails' do
      let_it_be(:private_project) { create(:project, :private) }
      let_it_be(:related2) { create(:work_item, project: private_project) }

      it 'adds valid items and returns an error message for failed item' do
        expect do
          post_graphql_mutation(mutation, current_user: current_user)
        end.to change { WorkItems::RelatedWorkItemLink.count }.by(1)

        expect(mutation_response['errors']).to contain_exactly(
          "Item with ID: #{related2.id} cannot be added. " \
            "You don't have permission to perform this action."
        )
      end

      context 'when a work item does not exist' do
        let(:input) do
          {
            'id' => work_item.to_global_id.to_s,
            'workItemsIds' => ["gid://gitlab/WorkItem/#{non_existing_record_id}"]
          }
        end

        it 'returns an error message' do
          expect do
            post_graphql_mutation(mutation, current_user: current_user)
          end.not_to change { WorkItems::RelatedWorkItemLink.count }

          expect_graphql_errors_to_include("Couldn't find WorkItem with 'id'=\"#{non_existing_record_id}\"")
        end
      end

      context 'when there are more than the max allowed items to link' do
        let(:max_work_items) { Mutations::WorkItems::LinkedItems::Base::MAX_WORK_ITEMS }
        let(:ids_to_link) { (0..max_work_items).map { |i| "gid://gitlab/WorkItem/#{i}" } }
        let(:error_msg) { "No more than #{max_work_items} work items can be modified at the same time." }

        it 'returns an error message' do
          expect do
            post_graphql_mutation(mutation, current_user: current_user)
          end.not_to change { WorkItems::RelatedWorkItemLink.count }

          expect_graphql_errors_to_include(error_msg)
        end
      end
    end
  end
end
