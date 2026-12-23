# frozen_string_literal: true

module Mutations
  module Ci
    module Runner
      # The runners a bulk runner mutation acts on, and the projects and groups it checks a token on.
      module BulkRunnerTargets
        private

        # @note When the request's token is checked, the runners are read once, the token is checked on the
        #   project or group of each one, and only those runners are returned, in the same order, so the service
        #   acts on no runner the check did not read, and its own limit keeps the runners with the highest ids.
        def find_checked_runners_by_ids(ids, limit)
          runners = find_all_runners_by_ids(ids, limit)

          unless granular_scope_authorization.checks_token?(context)
            authorize_granular_token_targets!([])
            return runners
          end

          runners = runners.with_owner.to_a
          authorize_granular_token_targets!(owners_of(runners))

          ::Ci::Runner.id_in(runners.map(&:id).sort).ordered
        end

        # @note Ordered by id, so the same ids always select the same runners when there are more than limit + 1.
        def find_all_runners_by_ids(ids, limit)
          return ::Ci::Runner.none if ids.blank?

          ::Ci::Runner.id_in(ids).ordered.limit(limit + 1)
        end

        # @note A runner without a project or group to check the token on, an instance runner or
        #   one whose project or group no longer exists, refuses a fine-grained token.
        def owners_of(runners)
          runners.filter_map do |runner|
            owner = runner.owner unless runner.instance_type?
            next owner if owner

            raise_resource_not_available_error! if context[:access_token].granular?
          end
        end
      end
    end
  end
end
