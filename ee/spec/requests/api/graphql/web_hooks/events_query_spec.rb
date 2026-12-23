# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying for webhook events', feature_category: :webhooks do
  include GraphqlHelpers

  describe 'webhook events on a group hook' do
    let_it_be(:group_hook) { create(:group_hook) }
    let_it_be(:user) { create(:user) }
    let_it_be(:current_user) { user }
    let_it_be(:webhook_events) { create_list(:web_hook_log, 5, web_hook: group_hook) }

    let(:query) do
      graphql_query_for(
        'group',
        { 'fullPath' => group_hook.group.full_path },
        <<~GRAPHQL
          webhook(id: "#{GitlabSchema.id_from_object(group_hook)}") {
            webhookEvents {
              nodes {
                id
              }
            }
          }
        GRAPHQL
      )
    end

    context 'when the user is authorized' do
      before_all do
        group_hook.group.add_owner(current_user)
      end

      before do
        post_graphql(query, current_user: current_user)
      end

      it 'returns webhook events' do
        response_ids = graphql_data_at('group', 'webhook', 'webhookEvents', 'nodes', 'id')
        expected_ids = group_hook.web_hook_logs.map { |web_hook_log| GitlabSchema.id_from_object(web_hook_log).to_s }

        expect(response_ids).to match_array(expected_ids)
      end
    end

    context 'when the user is not authorized' do
      before_all do
        group_hook.group.add_maintainer(current_user)
      end

      before do
        post_graphql(query, current_user: current_user)
      end

      it 'does not return webhook events' do
        response_id = graphql_data_at('group', 'webhook', 'webhookEvents')

        expect(response_id).to be_nil
      end
    end

    context 'with a granular personal access token' do
      let_it_be(:owner) { create(:user, owner_of: group_hook.group) }
      let_it_be(:webhook_event) { create(:web_hook_log, web_hook: group_hook) }

      let(:user) { owner }
      let(:boundary_object) { group_hook.group }
      let(:request) { post_graphql(event_query, token: { personal_access_token: pat }) }
      let(:event_query) do
        graphql_query_for(
          'group',
          { 'fullPath' => group_hook.group.full_path },
          <<~GRAPHQL
            webhook(id: "#{GitlabSchema.id_from_object(group_hook)}") {
              #{hook_fields}
            }
          GRAPHQL
        )
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_group, :read_webhook_event] do
        let(:hook_fields) { 'webhookEvents { nodes { id } }' }
        let(:skipped_data_path) { %i[group webhook webhookEvents nodes id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_group, :read_webhook_event] do
        let(:hook_fields) { %(webhookEvent(id: "#{GitlabSchema.id_from_object(webhook_event)}") { id }) }
        let(:skipped_data_path) { %i[group webhook webhookEvent id] }
      end
    end
  end
end
