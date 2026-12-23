# frozen_string_literal: true

module API
  module Entities
    module Cells
      class EncryptionKeyRotation < Grape::Entity
        expose :key_family, documentation: { type: 'String', example: 'db_key_base' }
        expose :status, documentation: {
          type: 'String', values: ::Cells::EncryptionKeyRotationsPresenter::KEY_FAMILY_STATUSES, example: 'in_progress'
        }
        expose :rotation_id, documentation: { type: 'String', example: '3f9a1c0d2b7e4a65', nullable: true }
        expose :first_seen_at, documentation: { type: 'DateTime', example: '2026-12-01T10:00:00Z', nullable: true }
        expose :completed, documentation: { type: 'Boolean', example: false }
        expose :completed_at, documentation: { type: 'DateTime', example: '2026-12-03T08:00:00Z', nullable: true }
        expose :tables, using: ::API::Entities::Cells::EncryptionKeyRotationTable,
          documentation: { is_array: true }
      end
    end
  end
end
