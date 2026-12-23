# frozen_string_literal: true

module Ai
  module SoftwareFactory
    # The work of the Software Factory on one root work item.
    class Run < ::ApplicationRecord
      self.table_name = 'ai_software_factory_runs'

      belongs_to :project, optional: false
      belongs_to :user, optional: true
      belongs_to :item_version,
        class_name: 'Ai::Catalog::ItemVersion',
        foreign_key: :ai_catalog_item_version_id,
        optional: true,
        inverse_of: false

      attr_readonly :project_id, :user_id, :ai_catalog_item_version_id, :factory_definition_version
    end
  end
end
