# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.workItem.userPermissions.createWorkItemDecision', feature_category: :team_planning do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, :private) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:guest) { create(:user, guest_of: project) }
  let_it_be(:work_item) { create(:work_item, project: project) }

  let(:query) do
    graphql_query_for(:work_item, { id: work_item.to_global_id.to_s },
      'userPermissions { createWorkItemDecision }')
  end

  let(:permission) { graphql_data_at(:work_item, :user_permissions, :create_work_item_decision) }

  context 'when the user is a reporter' do
    it 'returns true' do
      post_graphql(query, current_user: reporter)

      expect(permission).to be(true)
    end
  end

  context 'when the user is a guest' do
    it 'returns false' do
      post_graphql(query, current_user: guest)

      expect(permission).to be(false)
    end
  end

  context 'when the project is archived' do
    before do
      project.update!(archived: true)
    end

    it 'returns false' do
      post_graphql(query, current_user: reporter)

      expect(permission).to be(false)
    end
  end
end
