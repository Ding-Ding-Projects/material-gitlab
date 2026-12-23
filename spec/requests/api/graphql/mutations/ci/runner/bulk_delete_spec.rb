# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'BulkRunnerDelete', feature_category: :runner_core do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: create(:group)) }
  let_it_be(:user) { create(:user, owner_of: group, maintainer_of: project) }
  let_it_be(:project_runner) { create(:ci_runner, :project, projects: [project]) }
  let_it_be(:group_runner) { create(:ci_runner, :group, groups: [group]) }

  let(:mutation) do
    graphql_mutation(
      :bulk_runner_delete,
      { ids: target_runners.map { |runner| runner.to_global_id.to_s } },
      'deletedCount deletedIds errors'
    )
  end

  let(:mutation_response) { graphql_mutation_response(:bulk_runner_delete) }
  let(:delete_runner_permission) { ::Authz::PermissionGroups::Assignable.preferred_for_permission(:delete_runner).name }

  def granular_pat_for(*boundary_objects, permission: delete_runner_permission)
    boundaries = boundary_objects.map { |boundary_object| ::Authz::Boundary.for(boundary_object) }

    create(:granular_pat, user: user, boundary: boundaries.first, permissions: [permission],
      additional_scopes: boundaries.drop(1).map { |boundary| { boundary: boundary, permissions: [permission] } })
  end

  describe 'granular token authorization' do
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }

    context 'with a project runner' do
      let(:target_runners) { [project_runner] }

      it_behaves_like 'authorizing granular token permissions for GraphQL', :delete_runner do
        let(:boundary_object) { project }
      end
    end

    context 'with a group runner' do
      let(:target_runners) { [group_runner] }

      it_behaves_like 'authorizing granular token permissions for GraphQL', :delete_runner do
        let(:boundary_object) { group }
      end
    end

    context 'with a project runner and a group runner' do
      let(:target_runners) { [project_runner, group_runner] }

      context 'when the token covers the project and the group' do
        let(:pat) { granular_pat_for(project, group) }

        it 'deletes both runners', :aggregate_failures do
          expect { request }.to change { Ci::Runner.id_in(target_runners.map(&:id)).count }.from(2).to(0)

          expect_graphql_errors_to_be_empty
          expect(mutation_response['deletedIds'])
            .to match_array(target_runners.map { |runner| runner.to_global_id.to_s })
          expect(mutation_response['errors']).to be_empty
        end
      end

      context 'when the token covers only one of them' do
        where(:covered_boundary) do
          [ref(:project), ref(:group)]
        end

        with_them do
          let(:pat) { granular_pat_for(covered_boundary) }

          it 'returns an access error and deletes no runner', :aggregate_failures do
            expect { request }.not_to change { Ci::Runner.id_in(target_runners.map(&:id)).count }

            expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
          end
        end
      end
    end

    context 'when the runners the token was checked on are deleted before the service runs' do
      let_it_be(:other_project_runners) { create_list(:ci_runner, 2, :project, projects: [project]) }

      let(:target_runners) { [project_runner, *other_project_runners] }
      let(:pat) { granular_pat_for(project) }

      before do
        stub_const('Ci::Runners::BulkDeleteRunnersService::RUNNER_LIMIT', 1)

        allow(::Ci::Runners::BulkDeleteRunnersService).to receive(:new).and_wrap_original do |original, **kwargs|
          kwargs[:runners].to_a.each(&:destroy!)
          original.call(**kwargs)
        end
      end

      it 'deletes no runner the token was not checked on' do
        expect { request }.to change { Ci::Runner.id_in(target_runners.map(&:id)).count }.from(3).to(1)
      end
    end

    context 'with more runners than the limit, the first of them one the token cannot be checked on' do
      let_it_be(:instance_runner) { create(:ci_runner, :instance) }
      let_it_be(:project_runners) { create_list(:ci_runner, 3, :project, projects: [project]) }

      let(:target_runners) { [instance_runner, *project_runners] }
      let(:pat) { granular_pat_for(project) }

      before do
        stub_const('Ci::Runners::BulkDeleteRunnersService::RUNNER_LIMIT', 2)
      end

      it 'checks and deletes the runners with the highest ids', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(mutation_response['errors']).to include(/Can only delete up to 2 runners per call/)
        expect(mutation_response['deletedIds'])
          .to match_array(project_runners.last(2).map { |runner| runner.to_global_id.to_s })
        expect(Ci::Runner.id_in(target_runners.map(&:id)))
          .to contain_exactly(instance_runner, project_runners.first)
      end
    end

    context 'when the token only holds read_runner' do
      let(:target_runners) { [project_runner] }
      let(:pat) do
        granular_pat_for(project,
          permission: ::Authz::PermissionGroups::Assignable.preferred_for_permission(:read_runner).name)
      end

      it 'returns an access error and deletes no runner', :aggregate_failures do
        expect { request }.not_to change { Ci::Runner.id_in(project_runner.id).count }

        expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
      end
    end

    context 'with a runner that has no project or group' do
      let_it_be(:admin) { create(:admin) }
      let_it_be(:instance_runner) { create(:ci_runner, :instance) }
      let_it_be(:orphaned_runner) { create(:ci_runner, :project, :without_projects) }

      let(:pat) do
        create(:granular_pat, user: admin, boundary: ::Authz::Boundary.for(:instance),
          permissions: [delete_runner_permission])
      end

      where(:target_runner) do
        [ref(:instance_runner), ref(:orphaned_runner)]
      end

      with_them do
        let(:target_runners) { [target_runner] }

        it 'returns an access error and keeps the runner', :aggregate_failures do
          expect { request }.not_to change { Ci::Runner.id_in(target_runner.id).count }

          expect_graphql_errors_to_include(::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
        end
      end

      context 'with a legacy token on an instance runner' do
        let(:target_runners) { [instance_runner] }
        let(:pat) { create(:personal_access_token, :admin_mode, user: admin) }

        it 'deletes the runner', :aggregate_failures do
          expect { request }.to change { Ci::Runner.id_in(instance_runner.id).count }.from(1).to(0)

          expect(mutation_response['deletedIds']).to eq([instance_runner.to_global_id.to_s])
        end
      end
    end
  end

  context 'for N+1 Query with a fine-grained token', :request_store do
    let_it_be(:project_runners) { create_list(:ci_runner, 3, :project, projects: [project]) }
    let(:pat) { granular_pat_for(project) }

    def post_mutation(runners)
      mutation = graphql_mutation(:bulk_runner_delete, { ids: runners.map { |runner| runner.to_global_id.to_s } },
        'deletedCount errors')

      post_graphql_mutation(mutation, token: { personal_access_token: pat })
    end

    before do
      allow(::Ci::Runners::BulkDeleteRunnersService).to receive(:new).and_return(
        instance_double(::Ci::Runners::BulkDeleteRunnersService,
          execute: ServiceResponse.success(payload: { deleted_count: 0, deleted_ids: [], errors: [] }))
      )
    end

    it 'does not cause N+1 queries when checking the token on the runner owners' do
      post_mutation([project_runners.first])
      control = ActiveRecord::QueryRecorder.new { post_mutation([project_runners.first]) }

      expect { post_mutation(project_runners) }.not_to exceed_query_limit(control)
    end
  end
end
