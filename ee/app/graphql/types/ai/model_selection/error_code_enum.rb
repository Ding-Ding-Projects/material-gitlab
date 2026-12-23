# frozen_string_literal: true

module Types
  module Ai
    module ModelSelection
      class ErrorCodeEnum < BaseEnum
        graphql_name 'AiModelSelectionErrorCode'
        description 'Machine-readable codes for errors returned when updating the selected model.'

        value 'MODEL_REQUIRES_CREDITS',
          value: :model_requires_credits,
          description: 'Selected model requires purchased GitLab Credits.'

        def self.codes
          values.each_value.map(&:value)
        end
      end
    end
  end
end
