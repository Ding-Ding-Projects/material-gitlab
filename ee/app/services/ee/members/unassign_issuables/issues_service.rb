# frozen_string_literal: true

module EE
  module Members
    module UnassignIssuables
      module IssuesService
        extend ::Gitlab::Utils::Override

        private

        override :preload_issuables
        def preload_issuables(assignees_batch)
          return unless ::Feature.enabled?(:npzero_preload_requirement_in_unassign_issuables, entity)

          ActiveRecord::Associations::Preloader.new(
            records: assignees_batch.filter_map(&:issue),
            associations: :requirement
          ).call
        end
      end
    end
  end
end
