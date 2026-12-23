# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Homepage widgets in an Organization', feature_category: :organization do
  include GraphqlHelpers

  let_it_be_with_reload(:current_organization) { create(:organization) }
  let_it_be(:current_user, freeze: false) { create(:user, organization: current_organization) }

  let_it_be(:project, freeze: false) do
    create(:project, group: create(:group, organization: current_organization), developers: current_user)
  end

  let_it_be(:other_project, freeze: false) do
    create(:project, group: create(:group, organization: create(:organization)), developers: current_user)
  end

  let_it_be(:authored_merge_request) { create(:merge_request, source_project: project, author: current_user) }
  let_it_be(:other_authored_merge_request) do
    create(:merge_request, source_project: other_project, author: current_user)
  end

  let_it_be(:assigned_merge_request) do
    create(:merge_request, source_project: project, source_branch: 'assigned', assignees: [current_user])
  end

  let_it_be(:other_assigned_merge_request) do
    create(:merge_request, source_project: other_project, source_branch: 'assigned', assignees: [current_user])
  end

  let_it_be(:review_requested_merge_request) do
    create(:merge_request, source_project: project, source_branch: 'review', reviewers: [current_user])
  end

  let_it_be(:other_review_requested_merge_request) do
    create(:merge_request, source_project: other_project, source_branch: 'review', reviewers: [current_user])
  end

  let(:query) do
    <<~GRAPHQL
      {
        frecentProjects { id }
        currentUser {
          authoredMergeRequests(first: 8, sort: UPDATED_DESC, state: opened, includeAssigned: true) {
            count
            nodes { id }
          }
          reviewRequestedMergeRequests(first: 8, sort: UPDATED_DESC, state: opened) {
            count
            nodes { id }
          }
          starredProjects(first: 8) { nodes { id } }
        }
      }
    GRAPHQL
  end

  before_all do
    [project, other_project].each do |visited_project|
      create(:users_star_project, project: visited_project, user: current_user)
      create(:project_visit, target_user: current_user, target_project: visited_project)
    end
  end

  before do
    stub_current_data_context(organization: current_organization)
  end

  subject(:data) do
    post_graphql(query, current_user: current_user)

    graphql_data
  end

  def ids(nodes)
    nodes.pluck('id')
  end

  context 'when the Organization is not isolated' do
    it 'returns content from every Organization', :aggregate_failures do
      expect(ids(data['frecentProjects'])).to contain_exactly(project.to_gid.to_s, other_project.to_gid.to_s)

      user_data = data['currentUser']

      expect(user_data.dig('authoredMergeRequests', 'count')).to eq(4)
      expect(ids(user_data.dig('authoredMergeRequests', 'nodes'))).to contain_exactly(
        authored_merge_request.to_gid.to_s, other_authored_merge_request.to_gid.to_s,
        assigned_merge_request.to_gid.to_s, other_assigned_merge_request.to_gid.to_s
      )
      expect(user_data.dig('reviewRequestedMergeRequests', 'count')).to eq(2)
      expect(ids(user_data.dig('reviewRequestedMergeRequests', 'nodes')))
        .to contain_exactly(review_requested_merge_request.to_gid.to_s,
          other_review_requested_merge_request.to_gid.to_s)
      expect(ids(user_data.dig('starredProjects', 'nodes')))
        .to contain_exactly(project.to_gid.to_s, other_project.to_gid.to_s)
    end

    context 'when filtering authored merge requests by group' do
      let(:query) do
        <<~GRAPHQL
          {
            currentUser {
              authoredMergeRequests(groupId: "#{other_project.group.to_gid}") { nodes { id } }
            }
          }
        GRAPHQL
      end

      it 'returns the merge requests in the group' do
        expect(ids(data.dig('currentUser', 'authoredMergeRequests', 'nodes')))
          .to contain_exactly(other_authored_merge_request.to_gid.to_s)
      end
    end
  end

  context 'when the Organization is isolated' do
    include_context 'with an isolated current organization'

    it 'returns only content from the Organization', :aggregate_failures do
      expect(ids(data['frecentProjects'])).to contain_exactly(project.to_gid.to_s)

      user_data = data['currentUser']

      expect(user_data.dig('authoredMergeRequests', 'count')).to eq(2)
      expect(ids(user_data.dig('authoredMergeRequests', 'nodes')))
        .to contain_exactly(authored_merge_request.to_gid.to_s, assigned_merge_request.to_gid.to_s)
      expect(user_data.dig('reviewRequestedMergeRequests', 'count')).to eq(1)
      expect(ids(user_data.dig('reviewRequestedMergeRequests', 'nodes')))
        .to contain_exactly(review_requested_merge_request.to_gid.to_s)
      expect(ids(user_data.dig('starredProjects', 'nodes'))).to contain_exactly(project.to_gid.to_s)
    end

    it_behaves_like 'N+1 query check' do
      let(:add_records) do
        -> do
          create(:merge_request, :unique_branches, source_project: project, author: current_user)
          create(:merge_request, :unique_branches, source_project: project, assignees: [current_user])
          create(:merge_request, :unique_branches, source_project: project, reviewers: [current_user])
        end
      end

      def execute_query
        post_graphql(query, current_user: current_user)
      end
    end

    context 'when filtering authored merge requests by a group from another Organization' do
      let(:query) do
        <<~GRAPHQL
          {
            currentUser {
              authoredMergeRequests(groupId: "#{other_project.group.to_gid}") { count nodes { id } }
            }
          }
        GRAPHQL
      end

      it 'returns no merge requests', :aggregate_failures do
        merge_requests = data.dig('currentUser', 'authoredMergeRequests')

        expect(graphql_errors).to be_nil
        expect(merge_requests['count']).to eq(0)
        expect(merge_requests['nodes']).to be_empty
      end
    end

    context 'when a banned author from another Organization has a merge request assigned to the user' do
      let_it_be(:banned_author, freeze: false) { create(:user, organization: other_project.organization) }

      let_it_be(:hidden_merge_request) do
        create(:merge_request, source_project: project, source_branch: 'banned', author: banned_author,
          assignees: [current_user])
      end

      before_all do
        banned_author.ban!
      end

      it 'leaves the merge request out of the count', :aggregate_failures do
        merge_requests = data.dig('currentUser', 'authoredMergeRequests')

        expect(merge_requests['count']).to eq(2)
        expect(ids(merge_requests['nodes']))
          .to contain_exactly(authored_merge_request.to_gid.to_s, assigned_merge_request.to_gid.to_s)
      end
    end

    context 'when a filter names a user from another Organization' do
      let_it_be(:other_user, freeze: false) { create(:user, organization: other_project.organization) }
      let_it_be(:colleague, freeze: false) { create(:user, organization: current_organization) }

      let_it_be(:reviewed_by_other_user) do
        create(:merge_request, source_project: project, source_branch: 'other-user', author: current_user,
          reviewers: [other_user])
      end

      let_it_be(:reviewed_by_colleague) do
        create(:merge_request, source_project: project, source_branch: 'colleague', author: current_user,
          reviewers: [colleague])
      end

      let(:query) do
        <<~GRAPHQL
          {
            currentUser {
              authoredMergeRequests(#{filter}) { count nodes { id } }
            }
          }
        GRAPHQL
      end

      context 'when excluding merge requests the user is the only reviewer of' do
        let(:filter) { %(not: { onlyReviewer: true, reviewerUsername: "#{other_user.username}" }) }

        it 'applies the filter', :aggregate_failures do
          merge_requests = data.dig('currentUser', 'authoredMergeRequests')

          expect(graphql_errors).to be_nil
          expect(ids(merge_requests['nodes'])).to contain_exactly(reviewed_by_colleague.to_gid.to_s)
        end
      end

      context 'when including merge requests with no reviewers or only that reviewer' do
        let(:filter) { %(or: { reviewerWildcard: NONE, onlyReviewerUsername: "#{other_user.username}" }) }

        it 'applies the filter', :aggregate_failures do
          merge_requests = data.dig('currentUser', 'authoredMergeRequests')

          expect(graphql_errors).to be_nil
          expect(ids(merge_requests['nodes']))
            .to contain_exactly(authored_merge_request.to_gid.to_s, reviewed_by_other_user.to_gid.to_s)
        end
      end
    end

    context 'when only the connection scopes the relation' do
      let(:query) do
        <<~GRAPHQL
          {
            currentUser {
              authoredMergeRequests(first: 8, state: opened, includeAssigned: true) { count nodes { id } }
              reviewRequestedMergeRequests(first: 8, state: opened) { count nodes { id } }
              starredProjects(first: 8) { nodes { id } }
            }
          }
        GRAPHQL
      end

      before do
        allow_next_instances_of(MergeRequestsFinder, 2) do |finder|
          allow(finder).to receive(:execute)
            .and_return(MergeRequest.id_in([authored_merge_request, other_authored_merge_request]))
        end

        allow_next_instance_of(StarredProjectsFinder) do |finder|
          allow(finder).to receive(:execute).and_return(Project.id_in([project, other_project]))
        end
      end

      it 'scopes the records the connection loads', :aggregate_failures do
        user_data = data['currentUser']

        %w[authoredMergeRequests reviewRequestedMergeRequests].each do |field|
          expect(user_data.dig(field, 'count')).to eq(1)
          expect(ids(user_data.dig(field, 'nodes'))).to contain_exactly(authored_merge_request.to_gid.to_s)
        end

        expect(ids(user_data.dig('starredProjects', 'nodes'))).to contain_exactly(project.to_gid.to_s)
      end
    end
  end
end
