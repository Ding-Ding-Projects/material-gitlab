# frozen_string_literal: true

module WorkItems
  class AgentPlanVersion < ApplicationRecord
    include Gitlab::ExternallyStoredField

    self.table_name = 'work_item_agent_plan_versions'

    externally_stored_field :content
    mount_external_storage ::WorkItems::AgentPlanVersionContentUploader

    belongs_to :agent_plan, class_name: 'WorkItems::AgentPlan', foreign_key: :work_item_id, inverse_of: :versions
    belongs_to :namespace
    belongs_to :author, class_name: 'User', optional: true
    belongs_to :workflow, class_name: 'Ai::DuoWorkflows::Workflow', optional: true, inverse_of: false

    validates :agent_plan, :namespace_id, presence: true
    validates :content, presence: true, length: { maximum: ::WorkItems::AgentPlan::CONTENT_LENGTH_MAX }

    populate_sharding_key :namespace_id, source: :agent_plan
  end
end
