# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying for webhook events', feature_category: :webhooks do
  include GraphqlHelpers

  describe 'webhook events on a project hook' do
    let_it_be(:project_hook) { create(:project_hook) }
    let_it_be(:user) { create(:user) }
    let_it_be(:current_user) { user }
    let_it_be(:webhook_events) { create_list(:web_hook_log, 5, web_hook: project_hook) }

    let(:query) do
      graphql_query_for(
        'project',
        { 'fullPath' => project_hook.project.full_path },
        <<~GRAPHQL
          webhook(id: "#{GitlabSchema.id_from_object(project_hook)}") {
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
        project_hook.project.add_maintainer(current_user)
      end

      before do
        post_graphql(query, current_user: current_user)
      end

      it 'returns webhook events' do
        response_ids = graphql_data_at('project', 'webhook', 'webhookEvents', 'nodes', 'id')
        expected_ids = project_hook.web_hook_logs.map { |web_hook_log| GitlabSchema.id_from_object(web_hook_log).to_s }

        expect(response_ids).to match_array(expected_ids)
      end
    end

    context 'when the user is not authorized' do
      before_all do
        project_hook.project.add_developer(current_user)
      end

      before do
        post_graphql(query, current_user: current_user)
      end

      it 'does not return webhook events' do
        response_id = graphql_data_at('project', 'webhook', 'webhookEvents')

        expect(response_id).to be_nil
      end
    end

    context 'with a granular personal access token' do
      let_it_be(:maintainer) { create(:user, maintainer_of: project_hook.project) }
      let_it_be(:webhook_event) do
        create(:web_hook_log, web_hook: project_hook,
          request_headers: { 'X-Request-Header' => 'request' },
          response_headers: { 'X-Response-Header' => 'response' })
      end

      let(:user) { maintainer }
      let(:boundary_object) { project_hook.project }
      let(:request) { post_graphql(event_query, token: { personal_access_token: pat }) }
      let(:event_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project_hook.project.full_path },
          <<~GRAPHQL
            webhook(id: "#{GitlabSchema.id_from_object(project_hook)}") {
              #{hook_fields}
            }
          GRAPHQL
        )
      end

      let(:event_id) { GitlabSchema.id_from_object(webhook_event) }

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_webhook_event] do
        let(:hook_fields) { 'webhookEvents { nodes { id } }' }
        let(:skipped_data_path) { %i[project webhook webhookEvents nodes id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_webhook_event] do
        let(:hook_fields) { %(webhookEvent(id: "#{event_id}") { id }) }
        let(:skipped_data_path) { %i[project webhook webhookEvent id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_webhook_event] do
        let(:hook_fields) { %(webhookEvent(id: "#{event_id}") { requestHeaders { name } }) }
        let(:skipped_data_path) { %i[project webhook webhookEvent requestHeaders name] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_webhook_event] do
        let(:hook_fields) { %(webhookEvent(id: "#{event_id}") { responseHeaders { name } }) }
        let(:skipped_data_path) { %i[project webhook webhookEvent responseHeaders name] }
      end
    end
  end

  describe 'request data that is not a JSON object' do
    let_it_be(:project_hook) { create(:project_hook) }
    let_it_be(:current_user) { create(:user, maintainer_of: project_hook.project) }
    let_it_be(:webhook_event) { create(:web_hook_log, web_hook: project_hook, request_data: [{ 'key' => 'value' }]) }

    let(:query) do
      graphql_query_for(
        'project',
        { 'fullPath' => project_hook.project.full_path },
        <<~GRAPHQL
          webhook(id: "#{GitlabSchema.id_from_object(project_hook)}") {
            webhookEvents {
              nodes {
                requestData
              }
            }
          }
        GRAPHQL
      )
    end

    before do
      post_graphql(query, current_user: current_user)
    end

    it 'returns the request data' do
      expect(graphql_errors).to be_nil
      expect(graphql_data_at('project', 'webhook', 'webhookEvents', 'nodes', 0, 'requestData'))
        .to eq([{ 'key' => 'value' }].to_s)
    end
  end
end
