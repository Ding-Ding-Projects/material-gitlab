# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Updating a work item saved view', feature_category: :planning_views do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:current_user) { create(:user, developer_of: group) }

  let_it_be_with_reload(:project_saved_view) do
    create(
      :saved_view,
      namespace: project.project_namespace,
      author: current_user,
      name: 'Original name',
      filter_data: { state: 'opened' }
    )
  end

  let_it_be(:group_saved_view) do
    create(:saved_view, namespace: group, author: current_user)
  end

  describe 'filters input' do
    let(:input) do
      {
        id: project_saved_view.to_global_id.to_s,
        name: 'Updated name',
        filters: filters
      }
    end

    let(:mutation) { graphql_mutation(:workItemSavedViewUpdate, input, 'errors') }
    let(:mutation_response) { graphql_mutation_response(:workItemSavedViewUpdate) }

    subject(:request) { post_graphql_mutation(mutation, current_user: current_user) }

    context 'when filters are null' do
      let(:filters) { nil }

      it 'updates other attributes and leaves existing filters unchanged', :aggregate_failures do
        request

        expect(response).to have_gitlab_http_status(:success)
        expect(mutation_response['errors']).to be_empty
        expect(project_saved_view.reload).to have_attributes(
          name: 'Updated name',
          filter_data: { 'state' => 'opened' }
        )
      end
    end

    context 'when filters are empty' do
      let(:filters) { {} }

      it 'clears existing filters', :aggregate_failures do
        request

        expect(mutation_response['errors']).to be_empty
        expect(project_saved_view.reload.filter_data).to eq({})
      end
    end
  end

  describe 'displaySettings input' do
    let(:input) { { id: project_saved_view.to_global_id.to_s, displaySettings: display_settings } }
    let(:mutation) { graphql_mutation(:workItemSavedViewUpdate, input, 'errors') }
    let(:mutation_response) { graphql_mutation_response(:workItemSavedViewUpdate) }

    subject(:request) { post_graphql_mutation(mutation, current_user: current_user) }

    context 'with groupBy' do
      let(:display_settings) { { 'groupBy' => { 'property' => 'status' }, 'groupSort' => 'manual' } }

      it 'saves the grouping', :aggregate_failures do
        request

        expect(mutation_response['errors']).to be_empty
        expect(project_saved_view.reload.display_settings).to eq(display_settings)
      end
    end

    context 'with an unsupported groupBy property' do
      let(:display_settings) { { 'groupBy' => { 'property' => 'milestone' } } }

      it 'returns a validation error and keeps the display settings', :aggregate_failures do
        expect { request }.not_to change { project_saved_view.reload.display_settings }

        expect(mutation_response['errors']).to include('Display settings must be a valid json schema')
      end
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :update_work_item_saved_view do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:mutation) do
      graphql_mutation(
        :workItemSavedViewUpdate,
        { id: project_saved_view.to_global_id.to_s, name: 'Updated project saved view' },
        'errors'
      )
    end

    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :update_work_item_saved_view do
    let(:user) { current_user }
    let(:boundary_object) { group }
    let(:mutation) do
      graphql_mutation(
        :workItemSavedViewUpdate,
        { id: group_saved_view.to_global_id.to_s, name: 'Updated group saved view' },
        'errors'
      )
    end

    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end
end
