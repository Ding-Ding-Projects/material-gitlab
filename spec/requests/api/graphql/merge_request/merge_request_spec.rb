# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.merge_request(id)', feature_category: :code_review_workflow do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :empty_repo) }
  # freeze: false because creating notes on the merge request touches the
  # noteable (Note#touch_noteable), which would raise FrozenError on a frozen
  # let_it_be record once ThrottledTouch's interval has elapsed.
  let_it_be(:merge_request, freeze: false) { create(:merge_request, source_project: project) }
  let_it_be(:current_user) { create(:user) }

  let(:merge_request_params) { { 'id' => global_id_of(merge_request) } }
  let(:merge_request_data) { graphql_data['mergeRequest'] }
  let(:merge_request_fields) { all_graphql_fields_for('MergeRequest'.classify) }

  let(:query) do
    graphql_query_for('mergeRequest', merge_request_params, merge_request_fields)
  end

  context 'when the user does not have access to the merge request' do
    it_behaves_like 'a working graphql query that returns no data' do
      before do
        post_graphql(query, current_user: current_user)
      end
    end
  end

  context 'when the merge request comes from a private fork' do
    include ProjectForksHelper

    let_it_be(:target_project) { create(:project, :repository, :public) }
    let_it_be(:fork_owner) { create(:user) }
    let_it_be(:forked_project) do
      fork_project(target_project, fork_owner, repository: true).tap do |fork|
        fork.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
      end
    end

    let_it_be(:fork_merge_request, freeze: false) do
      create(:merge_request, :skip_diff_creation, source_project: forked_project, target_project: target_project,
        source_branch: 'feature', target_branch: 'master')
    end

    let(:merge_request_params) { { 'id' => global_id_of(fork_merge_request) } }

    before do
      sha = fork_merge_request.commit_shas.first

      create(:note_on_commit, project: target_project, commit_id: sha, note: 'target commit comment',
        created_at: 2.minutes.ago)
      create(:note_on_commit, project: forked_project, commit_id: sha, note: 'private fork commit comment',
        created_at: 1.minute.ago)

      # Building discussions loads commit notes' commits from Gitaly, which this field doesn't declare.
      allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).and_call_original
      allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
        .with(having_attributes(message: a_string_including('discussions unexpectedly calls Gitaly')))
    end

    it 'does not return the fork commit notes to users who cannot read the fork', :aggregate_failures do
      field_selection = 'discussions { nodes { notes { nodes { body } } } }'

      post_graphql(graphql_query_for('mergeRequest', merge_request_params, field_selection),
        current_user: create(:user))

      bodies = graphql_dig_at(merge_request_data, :discussions, :nodes)
        .flat_map { |discussion| discussion['notes']['nodes'] }
        .pluck('body')

      expect(bodies).to include('target commit comment')
      expect(bodies).not_to include('private fork commit comment')
    end
  end

  context 'when the user does have access' do
    before do
      project.add_reporter(current_user)
    end

    it_behaves_like 'a noteable graphql type we can query' do
      let(:noteable) { merge_request }
      let(:project) { merge_request.project }
      let(:path_to_noteable) { [:merge_request] }

      def query(fields)
        graphql_query_for('mergeRequest', merge_request_params, fields)
      end
    end

    it 'returns the merge request' do
      post_graphql(query, current_user: current_user)

      expect(merge_request_data).to include(
        'title' => merge_request.title,
        'description' => merge_request.description
      )
    end

    context 'when selecting any single field' do
      where(:field) do
        scalar_fields_of('MergeRequest').map { |name| [name] }
      end

      with_them do
        it_behaves_like 'a working graphql query that returns data' do
          let(:merge_request_fields) do
            field
          end

          before do
            post_graphql(query, current_user: current_user)
          end

          it "returns the merge request and field #{params['field']}" do
            expect(merge_request_data.keys).to eq([field])
          end
        end
      end
    end

    context 'when selecting multiple fields' do
      let(:merge_request_fields) { ['title', 'description', 'author { username }'] }

      it 'returns the merge request with the specified fields' do
        post_graphql(query, current_user: current_user)

        expect(merge_request_data.keys).to eq %w[title description author]
        expect(merge_request_data['title']).to eq(merge_request.title)
        expect(merge_request_data['description']).to eq(merge_request.description)
        expect(merge_request_data['author']['username']).to eq(merge_request.author.username)
      end
    end

    describe 'reviewDiscussions' do
      let_it_be(:reviewer) { create(:user) }
      let_it_be(:review) { create(:review, author: reviewer, merge_request: merge_request, project: project) }

      let_it_be(:existing_thread_note) do
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project, note: 'earlier comment')
      end

      let_it_be(:review_reply) do
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project, author: reviewer,
          review: review, in_reply_to: existing_thread_note, note: 'review reply')
      end

      let_it_be(:review_thread_note) do
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project, author: reviewer,
          review: review, note: 'review thread')
      end

      let_it_be(:unrelated_note) do
        create(:note, noteable: merge_request, project: project, note: 'outside the review')
      end

      let_it_be(:other_review) { create(:review, author: reviewer, merge_request: merge_request, project: project) }
      let_it_be(:other_review_note) do
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project, author: reviewer,
          review: other_review, note: 'another review')
      end

      def review_discussion_bodies(review_gid)
        post_graphql(
          graphql_query_for('mergeRequest', merge_request_params, <<~GRAPHQL),
            reviewDiscussions(reviewId: "#{review_gid}") {
              nodes { notes { nodes { body reviewId } } }
            }
          GRAPHQL
          current_user: current_user
        )

        graphql_dig_at(merge_request_data, :review_discussions, :nodes)
          .map { |discussion| discussion['notes']['nodes'].pluck('body') }
      end

      it 'returns the discussions the review touched, each with all of its notes' do
        expect(review_discussion_bodies(review.to_global_id)).to eq([
          ['earlier comment', 'review reply'],
          ['review thread']
        ])
      end

      it 'returns nothing for a review without notes' do
        empty_review = create(:review, author: reviewer, merge_request: merge_request, project: project)

        expect(review_discussion_bodies(empty_review.to_global_id)).to be_empty
      end

      it 'returns nothing for a review of another merge request' do
        foreign_review = create(:review)
        create(:discussion_note_on_merge_request, noteable: foreign_review.merge_request,
          project: foreign_review.project, review: foreign_review)

        expect(review_discussion_bodies(foreign_review.to_global_id)).to be_empty
      end

      it 'does not run more queries for more discussions, replies, and authors', :aggregate_failures do
        measured_review = create(:review, author: reviewer, merge_request: merge_request, project: project)
        first_note = create(:discussion_note_on_merge_request, noteable: merge_request, project: project,
          author: reviewer, review: measured_review)
        create(:award_emoji, awardable: first_note, user: create(:user))

        review_query = graphql_query_for('mergeRequest', merge_request_params, <<~GRAPHQL)
          reviewDiscussions(reviewId: "#{measured_review.to_global_id}") {
            nodes {
              id
              resolved
              notes {
                nodes {
                  id body reviewId system
                  author { username }
                  awardEmoji { nodes { name user { username } } }
                }
              }
            }
          }
        GRAPHQL

        # Warm up, so one-off lookups do not count against the control.
        post_graphql(review_query, current_user: current_user)

        control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
          post_graphql(review_query, current_user: current_user)
        end

        thread_start = create(:discussion_note_on_merge_request, noteable: merge_request, project: project,
          author: create(:user))
        reply = create(:discussion_note_on_merge_request, noteable: merge_request, project: project,
          author: reviewer, review: measured_review, in_reply_to: thread_start)
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project,
          author: create(:user), in_reply_to: thread_start)
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project, author: reviewer,
          review: measured_review)
        create(:award_emoji, awardable: thread_start, user: create(:user))
        create(:award_emoji, awardable: reply, user: create(:user))

        expect { post_graphql(review_query, current_user: current_user) }
          .not_to exceed_all_query_limit(control)

        expect(graphql_dig_at(merge_request_data, :review_discussions, :nodes).size).to eq(3)
      end

      context 'when the review holds diff notes' do
        let_it_be(:diff_merge_request) { create(:merge_request) }
        let_it_be(:diff_project) { diff_merge_request.project }
        let_it_be(:diff_review) do
          create(:review, author: reviewer, merge_request: diff_merge_request, project: diff_project)
        end

        let(:merge_request_params) { { 'id' => global_id_of(diff_merge_request) } }

        before_all do
          diff_project.add_developer(current_user)
        end

        it 'does not run more queries for more diff discussions', :aggregate_failures do
          create(:diff_note_on_merge_request, noteable: diff_merge_request, project: diff_project,
            author: reviewer, review: diff_review)

          review_query = graphql_query_for('mergeRequest', merge_request_params, <<~GRAPHQL)
            reviewDiscussions(reviewId: "#{diff_review.to_global_id}") {
              nodes {
                id
                truncatedDiffLines { type oldLine newLine text }
                notes { nodes { id body reviewId author { username } } }
              }
            }
          GRAPHQL

          # Warm up, so one-off lookups do not count against the control.
          post_graphql(review_query, current_user: current_user)

          control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
            post_graphql(review_query, current_user: current_user)
          end

          other_file_note = create(:diff_note_on_merge_request, noteable: diff_merge_request, project: diff_project,
            author: reviewer, review: diff_review,
            position: build(:text_diff_position, :added, file: 'files/ruby/regex.rb', new_line: 22,
              diff_refs: diff_merge_request.diff_refs))
          create(:diff_note_on_merge_request, noteable: diff_merge_request, project: diff_project,
            author: create(:user), in_reply_to: other_file_note)

          expect { post_graphql(review_query, current_user: current_user) }
            .not_to exceed_all_query_limit(control)

          diff_line_sets = graphql_dig_at(merge_request_data, :review_discussions, :nodes)
            .pluck('truncatedDiffLines')

          expect(diff_line_sets.size).to eq(2)
          expect(diff_line_sets).to all(be_present)
        end
      end
    end

    describe 'discussionsWithActivity' do
      let_it_be(:label) { create(:label, project: project) }
      let_it_be(:milestone) { create(:milestone, project: project) }

      let_it_be(:user_comment) do
        create(:note, noteable: merge_request, project: project, note: 'a user comment')
      end

      let_it_be(:label_event) do
        create(:resource_label_event, merge_request: merge_request, label: label, action: 'add')
      end

      let_it_be(:milestone_event) do
        create(:resource_milestone_event, merge_request: merge_request, milestone: milestone, action: 'add')
      end

      let_it_be(:state_event) do
        create(:resource_state_event, merge_request: merge_request, state: :closed)
      end

      def notes_for(field_selection, field_key)
        post_graphql(
          graphql_query_for('mergeRequest', merge_request_params, field_selection),
          current_user: current_user
        )

        graphql_dig_at(merge_request_data, field_key, :nodes)
          .flat_map { |discussion| discussion['notes']['nodes'] }
      end

      it 'includes synthetic resource-event notes alongside user comments', :aggregate_failures do
        notes = notes_for(<<~GRAPHQL, :discussions_with_activity)
          discussionsWithActivity(first: 20) {
            nodes { notes { nodes { body system } } }
          }
        GRAPHQL

        expect(notes).to include(a_hash_including('body' => 'a user comment', 'system' => false))

        system_bodies = notes.select { |note| note['system'] }.pluck('body')

        expect(system_bodies).to include(
          a_string_matching(/added .*label/),
          a_string_matching(/changed milestone to/),
          a_string_matching(/\Aclosed/)
        )
      end

      it 'excludes synthetic notes when filtering to comments only', :aggregate_failures do
        notes = notes_for(<<~GRAPHQL, :discussions_with_activity)
          discussionsWithActivity(first: 20, filter: ONLY_COMMENTS) {
            nodes { notes { nodes { body system } } }
          }
        GRAPHQL

        expect(notes).to all(include('system' => false))
        expect(notes.pluck('body')).to include('a user comment')
      end

      it 'are absent from the standard discussions field', :aggregate_failures do
        notes = notes_for(<<~GRAPHQL, :discussions)
          discussions(first: 20) {
            nodes { notes { nodes { body system } } }
          }
        GRAPHQL

        bodies = notes.pluck('body')

        expect(bodies).to include('a user comment')
        expect(bodies).not_to include(a_string_matching(/added .*label/))
      end
    end

    context 'when passed a non-merge request gid' do
      let(:issue) { create(:issue) }

      it 'returns an error' do
        gid = issue.to_global_id.to_s
        merge_request_params['id'] = gid

        post_graphql(query, current_user: current_user)

        expect(graphql_errors).not_to be_nil
        expect(graphql_errors.first['message']).to eq("\"#{gid}\" does not represent an instance of MergeRequest")
      end
    end
  end
end
