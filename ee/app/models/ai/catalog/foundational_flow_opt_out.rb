# frozen_string_literal: true

module Ai
  module Catalog
    # A project's explicit opt-out from a foundational flow, kept so syncs from the group do not enable it again.
    class FoundationalFlowOptOut < ApplicationRecord
      self.table_name = 'foundational_flow_opt_outs'

      belongs_to :project
      belongs_to :catalog_item, class_name: 'Ai::Catalog::Item'

      validates :catalog_item_id, uniqueness: { scope: :project_id }

      scope :for_projects, ->(project_ids) { where(project_id: project_ids) }
      scope :for_catalog_items, ->(catalog_item_ids) { where(catalog_item_id: catalog_item_ids) }

      # @note Idempotent: keeps an existing opt-out for the pair.
      def self.opt_out!(project_id:, catalog_item_id:)
        insert(
          { project_id: project_id, catalog_item_id: catalog_item_id, created_at: Time.current },
          unique_by: %i[project_id catalog_item_id]
        )
      end

      def self.opt_in!(project_id:, catalog_item_id:)
        for_projects(project_id).for_catalog_items(catalog_item_id).delete_all
      end

      def self.catalog_item_ids_for_project(project_id)
        for_projects(project_id).limit(::Ai::Catalog::Item::FOUNDATIONAL_FLOWS_LIMIT).pluck(:catalog_item_id)
      end

      def self.project_catalog_item_pairs(project_ids)
        for_projects(project_ids).pluck(:project_id, :catalog_item_id) # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- callers pass one sync batch of projects
      end
    end
  end
end
