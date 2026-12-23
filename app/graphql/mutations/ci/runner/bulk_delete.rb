# frozen_string_literal: true

module Mutations
  module Ci
    module Runner
      class BulkDelete < BaseMutation
        graphql_name 'BulkRunnerDelete'

        include BulkRunnerTargets

        authorize_granular_token permissions: :delete_runner, per_target: true,
          boundaries: [{ boundary_type: :project }, { boundary_type: :group }]

        RunnerID = ::Types::GlobalIDType[::Ci::Runner]

        argument :ids, [RunnerID],
          required: false,
          description: 'IDs of the runners to delete.'

        field :deleted_count,
          ::GraphQL::Types::Int,
          null: true,
          description: 'Number of records effectively deleted. ' \
            'Only present if operation was performed synchronously.'

        field :deleted_ids,
          [RunnerID],
          null: true,
          description: 'IDs of records effectively deleted. ' \
            'Only present if operation was performed synchronously.'

        def resolve(**runner_attrs)
          ids = runner_attrs[:ids]
          limit = ::Ci::Runners::BulkDeleteRunnersService::RUNNER_LIMIT
          runners = find_checked_runners_by_ids(model_ids_of(ids.to_a), limit)

          if ids
            result = ::Ci::Runners::BulkDeleteRunnersService.new(runners: runners, current_user: current_user).execute
            result.payload.slice(:deleted_count, :deleted_ids, :errors)
          else
            { errors: [] }
          end
        end

        private

        def model_ids_of(global_ids)
          global_ids.filter_map { |gid| gid.model_id.to_i }
        end
      end
    end
  end
end
