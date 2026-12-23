# frozen_string_literal: true

module API
  module Entities
    module Cells
      class EncryptionKeyRotationTable < Grape::Entity
        expose :table_name, documentation: { type: 'String', example: 'web_hooks' }
        expose :status, documentation: {
          type: 'String', values: ::Cells::EncryptionKeyRotationsPresenter::TABLE_STATUSES, example: 'verification'
        }
        expose :pass, documentation: { type: 'Integer', example: 1, nullable: true }
      end
    end
  end
end
