# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'RunnerBulkPause', feature_category: :runner_core do
  include GraphqlHelpers

  let_it_be(:admin) { create(:admin) }

  let_it_be(:non_admin_user) { create(:user) }

  let!(:runners_active) { create_list(:ci_runner, 2) }
  let!(:runners_paused) { create_list(:ci_runner, 2, :paused) }
  let!(:all_runners) { runners_paused + runners_active }

  let(:mutation) do
    graphql_mutation(
      :runner_bulk_pause,
      mutation_params,
      <<-QL
        updatedCount
        updatedRunners {
          id
          paused
        }
        errors
      QL
    )
  end

  let(:mutation_response) { graphql_mutation_response(:runner_bulk_pause) }

  context 'when user is admin' do
    context 'when runners are active' do
      let(:mutation_params) do
        {
          ids: runners_active.map(&:to_global_id)
        }.deep_merge(mutation_scope_params)
      end

      context 'when asked to pause' do
        let(:mutation_scope_params) do
          {
            paused: true
          }
        end

        it 'pauses runners' do
          post_graphql_mutation(mutation, current_user: admin)
          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['errors']).to be_empty
          expect(mutation_response['updatedCount']).to eq(2)
          expect(mutation_response['updatedRunners']).to match_array(
            runners_active.map { |runner| a_graphql_entity_for(runner, paused: true) }
          )
        end
      end
    end

    context 'when runners are paused' do
      let(:mutation_params) do
        {
          ids: runners_paused.map(&:to_global_id)
        }.deep_merge(mutation_scope_params)
      end

      context 'when asked to unpause' do
        let(:mutation_scope_params) do
          {
            paused: false
          }
        end

        it 'unpauses runners' do
          post_graphql_mutation(mutation, current_user: admin)
          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['errors']).to be_empty
          expect(mutation_response['updatedCount']).to eq(2)
          expect(mutation_response['updatedRunners']).to match_array(
            runners_paused.map { |runner| a_graphql_entity_for(runner, paused: false) }
          )
        end
      end
    end

    context 'when runners have different active status' do
      let(:mutation_params) do
        {
          ids: all_runners.map(&:to_global_id)
        }.deep_merge(mutation_scope_params)
      end

      context 'when asked to unpause' do
        let(:mutation_scope_params) do
          {
            paused: false
          }
        end

        it 'unpauses every runner' do
          post_graphql_mutation(mutation, current_user: admin)
          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['errors']).to be_empty
          expect(mutation_response['updatedCount']).to eq(4)
          expect(mutation_response['updatedRunners']).to match_array(
            all_runners.map { |runner| a_graphql_entity_for(runner, paused: false) }
          )
        end
      end

      context 'when asked to pause' do
        let(:mutation_scope_params) do
          {
            paused: true
          }
        end

        it 'pauses every runner' do
          post_graphql_mutation(mutation, current_user: admin)
          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['errors']).to be_empty
          expect(mutation_response['updatedCount']).to eq(4)
          expect(mutation_response['updatedRunners']).to match_array(
            all_runners.map { |runner| a_graphql_entity_for(runner, paused: true) }
          )
        end
      end
    end

    context 'with empty id list provided' do
      let(:mutation_params) do
        {
          ids: [],
          paused: true
        }
      end

      it "doesn't fail" do
        post_graphql_mutation(mutation, current_user: admin)
        expect(response).to have_gitlab_http_status(:success)
        expect(mutation_response['errors']).to be_empty
        expect(mutation_response['updatedCount']).to eq(0)
      end
    end
  end

  context "when user doesn't have permission" do
    let(:mutation_params) do
      {
        ids: runners_active.map(&:to_global_id),
        paused: true
      }
    end

    it 'returns an error' do
      post_graphql_mutation(mutation, current_user: non_admin_user)
      expect(mutation_response['errors'][0]).to include "User does not have permission to update / pause"
    end
  end

  context 'when an admin signs in with a session', :enable_admin_mode do
    let(:mutation_params) { { ids: runners_active.map(&:to_global_id), paused: true } }

    before do
      sign_in(admin)
    end

    it 'pauses the runners', :aggregate_failures do
      post_graphql_mutation(mutation)

      expect(mutation_response['errors']).to be_empty
      expect(mutation_response['updatedRunners'].pluck('id'))
        .to match_array(runners_active.map { |runner| runner.to_global_id.to_s })
    end
  end

  describe 'granular token authorization' do
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, group: create(:group)) }
    let_it_be(:user) { create(:user, owner_of: group, maintainer_of: project) }
    let_it_be(:project_runner) { create(:ci_runner, :project, projects: [project]) }
    let_it_be(:group_runner) { create(:ci_runner, :group, groups: [group]) }

    let(:mutation_params) { { ids: target_runners.map(&:to_global_id), paused: true } }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
    let(:runner_permissions) do
      %i[update_runner read_runner].map do |permission|
        ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
      end
    end

    def granular_pat_for(*boundary_objects, permissions: runner_permissions)
      boundaries = boundary_objects.map { |boundary_object| ::Authz::Boundary.for(boundary_object) }

      create(:granular_pat, user: user, boundary: boundaries.first, permissions: permissions,
        additional_scopes: boundaries.drop(1).map { |boundary| { boundary: boundary, permissions: permissions } })
    end

    context 'with a project runner' do
      let(:target_runners) { [project_runner] }

      it_behaves_like 'authorizing granular token permissions for GraphQL', %i[update_runner read_runner] do
        let(:boundary_object) { project }
      end
    end

    context 'with a group runner' do
      let(:target_runners) { [group_runner] }

      it_behaves_like 'authorizing granular token permissions for GraphQL', %i[update_runner read_runner] do
        let(:boundary_object) { group }
      end
    end

    context 'with a project runner and a group runner' do
      let(:target_runners) { [project_runner, group_runner] }

      context 'when the token covers the project and the group' do
        let(:pat) { granular_pat_for(project, group) }

        it 'pauses both runners', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(mutation_response['updatedRunners'].pluck('id'))
            .to match_array(target_runners.map { |runner| runner.to_global_id.to_s })
          expect(target_runners.map { |runner| runner.reload.active }).to all(be(false))
        end
      end

      context 'when the token covers only one of them' do
        where(:covered_boundary) do
          [ref(:project), ref(:group)]
        end

        with_them do
          let(:pat) { granular_pat_for(covered_boundary) }

          it 'returns an access error and pauses no runner', :aggregate_failures do
            request

            expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
            expect(target_runners.map { |runner| runner.reload.active }).to all(be(true))
          end
        end
      end
    end

    context 'when the runners the token was checked on are deleted before the service runs' do
      let_it_be(:other_project_runners) { create_list(:ci_runner, 2, :project, projects: [project]) }

      let(:target_runners) { [project_runner, *other_project_runners] }
      let(:pat) { granular_pat_for(project) }

      before do
        stub_const('Ci::Runners::BulkPauseRunnersService::RUNNER_LIMIT', 1)

        allow(::Ci::Runners::BulkPauseRunnersService).to receive(:new).and_wrap_original do |original, **kwargs|
          kwargs[:runners].to_a.each(&:destroy!)
          original.call(**kwargs)
        end
      end

      it 'pauses no runner the token was not checked on' do
        request

        expect(Ci::Runner.id_in(target_runners.map(&:id)).map(&:active)).to eq([true])
      end
    end

    context 'with more runners than the limit, the first of them one the token cannot be checked on' do
      let_it_be(:instance_runner) { create(:ci_runner, :instance) }
      let_it_be(:project_runners) { create_list(:ci_runner, 3, :project, projects: [project]) }

      let(:target_runners) { [instance_runner, *project_runners] }
      let(:pat) { granular_pat_for(project) }

      before do
        stub_const('Ci::Runners::BulkPauseRunnersService::RUNNER_LIMIT', 2)
      end

      it 'checks and pauses the runners with the highest ids', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(mutation_response['errors']).to include(/Can only pause up to 2 runners per call/)
        expect(mutation_response['updatedRunners'].pluck('id'))
          .to match_array(project_runners.last(2).map { |runner| runner.to_global_id.to_s })
        expect(Ci::Runner.id_in(target_runners.map(&:id)).reject(&:active))
          .to match_array(project_runners.last(2))
      end
    end

    context 'when the token only holds read_runner' do
      let(:target_runners) { [project_runner] }
      let(:pat) do
        granular_pat_for(project,
          permissions: [::Authz::PermissionGroups::Assignable.preferred_for_permission(:read_runner).name])
      end

      it 'returns an access error and keeps the runner active', :aggregate_failures do
        request

        expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
        expect(project_runner.reload.active).to be(true)
      end
    end

    context 'with a runner that has no project or group' do
      let_it_be(:instance_runner) { create(:ci_runner, :instance) }
      let_it_be(:orphaned_runner) { create(:ci_runner, :project, :without_projects) }

      let(:pat) do
        create(:granular_pat, user: admin, boundary: ::Authz::Boundary.for(:instance), permissions: runner_permissions)
      end

      where(:target_runner) do
        [ref(:instance_runner), ref(:orphaned_runner)]
      end

      with_them do
        let(:target_runners) { [target_runner] }

        it 'returns an access error and keeps the runner active', :aggregate_failures do
          request

          expect_graphql_errors_to_include(::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
          expect(target_runner.reload.active).to be(true)
        end
      end

      context 'with a legacy token on an instance runner' do
        let(:target_runners) { [instance_runner] }
        let(:pat) { create(:personal_access_token, :admin_mode, user: admin) }

        it 'pauses the runner', :aggregate_failures do
          request

          expect(mutation_response['updatedRunners'].pluck('id')).to eq([instance_runner.to_global_id.to_s])
          expect(instance_runner.reload.active).to be(false)
        end
      end
    end
  end

  context 'for N+1 Query', :request_store do
    let_it_be(:user) { non_admin_user }
    let_it_be(:pat) { create(:personal_access_token, user: user, organization: user.organization) }
    let_it_be(:admin_pat) { create(:personal_access_token, user: admin, organization: admin.organization) }

    # update with collection itself triggers N+1 queries, so we are patching this method to
    # ensure that the select calls (specifically authorization checks) that are being tested are not impacted by this
    before do
      allow(Ci::Runner).to receive(:id_in).and_wrap_original do |original_method, ids|
        relation = original_method.call(ids)
        allow(relation).to receive(:update).and_return(relation.to_a)
        relation
      end
    end

    def mutation_with_runners(runner_ids)
      graphql_mutation(
        :runner_bulk_pause,
        {
          ids: runner_ids.map(&:to_global_id),
          paused: true
        },
        <<-QL
      updatedCount
      updatedRunners {
        id
        paused
      }
      errors
      QL
      )
    end

    def post_mutation(runners, current_user = user)
      token = current_user == admin ? { personal_access_token: admin_pat } : { personal_access_token: pat }
      post_graphql_mutation(mutation_with_runners(runners), current_user: current_user, token: token)
    end

    def expect_constant_queries(runners, current_user = user)
      single_runner = [runners.first]

      # Warm up: ensure last_used_at is set on the PAT so that
      # PersonalAccessTokens::LastUsedService skips its conditional writes
      # (last_used_at_needs_update? and last_used_ip_needs_update? both return
      # false for 10 minutes / 1 minute after the first use). Without this,
      # each QueryRecorder block would include extra INSERT/UPDATE queries from
      # the service, making the baseline non-deterministic.
      #
      # Also warm up every runner (not just single_runner) so both the control
      # and actual runs toggle already-paused/unpaused runners: this keeps the
      # comparison isolated to authorization/read queries instead of mixing in
      # the per-record UPDATE + callback cost of a genuine state change, which
      # scales with the number of runners regardless of any N+1 fix.
      post_mutation(runners, current_user)
      # Read the authorized count from the mutation's own response rather than
      # re-deriving it via Ability.allowed? in the spec: the mutation runs inside the
      # GraphQL request's admin-mode/sessionless-token bypass context, which a plain
      # Ability check here wouldn't replicate (e.g. it under-counts admin users).
      authorized_count = mutation_response['updatedCount']
      post_mutation(single_runner, current_user)

      control = ActiveRecord::QueryRecorder.new do
        post_mutation(single_runner, current_user)
      end

      # Each authorized runner beyond the control's single runner still needs its own
      # ActiveRecord#update call, which wraps a SAVEPOINT/RELEASE SAVEPOINT pair and runs the
      # tag_list audit-logging callback, regardless of whether the row's value actually changes.
      # That per-record cost is inherent to updating multiple records individually (the same is
      # true of the pre-existing Relation#update behavior) and isn't itself an N+1 to preload
      # away, so scale the allowed threshold with how many extra runners will be authorized.
      #
      # A small fixed allowance also covers the (non-scaling) root-ancestor and granular-token
      # enforcement-cache lookups, which run once more for a batch spanning more than one
      # project/namespace than for the control's single runner. This is a small margin above
      # the minimum observed in CI (rather than an exact count), since it varies slightly by a
      # query or two between otherwise-identical runs (e.g. across separate rspec jobs).
      extra_authorized_runners = authorized_count - 1
      per_record_update_overhead = 3 # SAVEPOINT + RELEASE SAVEPOINT + tag_list callback query
      fixed_overhead = 6 # root-ancestor preloader + granular-token enforcement-cache lookups

      expect do
        post_mutation(runners, current_user)
      end.not_to exceed_query_limit(control)
        .with_threshold(fixed_overhead + (extra_authorized_runners * per_record_update_overhead))
    end

    context 'with project runners' do
      let_it_be(:owner_project) { create(:project, owners: user) }
      let_it_be(:maintainer_project) { create(:project, maintainers: user) }
      let_it_be(:developer_project) { create(:project, developers: user) }

      context 'with single runner per project' do
        let_it_be(:owner_runner) { create(:ci_runner, :project, projects: [owner_project]) }
        let_it_be(:maintainer_runner) { create(:ci_runner, :project, projects: [maintainer_project]) }
        let_it_be(:developer_runner) { create(:ci_runner, :project, projects: [developer_project]) }

        it 'does not cause N+1 queries when checking authorization' do
          expect_constant_queries([owner_runner, maintainer_runner, developer_runner])
        end
      end

      context 'with multiple runners per project' do
        let_it_be(:owner_runners) { create_list(:ci_runner, 3, :project, projects: [owner_project]) }
        let_it_be(:maintainer_runners) { create_list(:ci_runner, 3, :project, projects: [maintainer_project]) }
        let_it_be(:developer_runners) { create_list(:ci_runner, 3, :project, projects: [developer_project]) }

        it 'does not cause N+1 queries with multiple runners per project' do
          expect_constant_queries(owner_runners + maintainer_runners + developer_runners)
        end
      end

      context 'with mixed project access levels' do
        let_it_be(:mixed_runners) do
          [
            create(:ci_runner, :project, projects: [owner_project]),
            create(:ci_runner, :project, projects: [maintainer_project]),
            create(:ci_runner, :project, projects: [developer_project])
          ]
        end

        it 'preloads runner policies efficiently across different access levels' do
          expect_constant_queries(mixed_runners)
        end
      end
    end

    context 'with group runners' do
      let_it_be(:owner_group) { create(:group, owners: user) }
      let_it_be(:maintainer_group) { create(:group, maintainers: user) }
      let_it_be(:developer_group) { create(:group, developers: user) }

      context 'with single runner per group' do
        let_it_be(:owner_group_runner) { create(:ci_runner, :group, groups: [owner_group]) }
        let_it_be(:maintainer_group_runner) { create(:ci_runner, :group, groups: [maintainer_group]) }
        let_it_be(:developer_group_runner) { create(:ci_runner, :group, groups: [developer_group]) }

        it 'does not cause N+1 queries for group runners' do
          expect_constant_queries([owner_group_runner, maintainer_group_runner, developer_group_runner])
        end
      end

      context 'with multiple runners per group' do
        let_it_be(:owner_group_runners) { create_list(:ci_runner, 3, :group, groups: [owner_group]) }
        let_it_be(:maintainer_group_runners) { create_list(:ci_runner, 3, :group, groups: [maintainer_group]) }

        it 'handles multiple group runners without N+1' do
          expect_constant_queries(owner_group_runners + maintainer_group_runners)
        end
      end
    end

    context 'with a fine-grained token' do
      let_it_be(:owner_project) { create(:project, owners: user) }
      let_it_be(:owner_runners) { create_list(:ci_runner, 3, :project, projects: [owner_project]) }
      let_it_be(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(owner_project),
          permissions: %i[update_runner read_runner].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      before do
        allow(::Ci::Runners::BulkPauseRunnersService).to receive(:new).and_return(
          instance_double(::Ci::Runners::BulkPauseRunnersService,
            execute: ServiceResponse.success(payload: { updated_count: 0, updated_runners: [], errors: [] }))
        )
      end

      it 'does not cause N+1 queries when checking the token on the runner owners' do
        post_mutation([owner_runners.first])
        control = ActiveRecord::QueryRecorder.new { post_mutation([owner_runners.first]) }

        expect { post_mutation(owner_runners) }.not_to exceed_query_limit(control)
      end
    end

    context 'with admin user and instance runners' do
      let_it_be(:instance_runners) { create_list(:ci_runner, 5, :instance) }

      it 'handles instance runners efficiently for admin users' do
        expect_constant_queries(instance_runners, admin)
      end
    end
  end
end
