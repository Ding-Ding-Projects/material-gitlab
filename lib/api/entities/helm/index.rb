# frozen_string_literal: true

module API
  module Entities
    module Helm
      class Index < Grape::Entity
        expose :api_version, as: :apiVersion, documentation: { type: 'String', example: 'v1' }
        expose :entries, documentation: { type: 'Hash' }
        expose :generated, documentation: { type: 'String', example: '2026-01-12T08:41:01.956Z' }
        expose :server_info, as: :serverInfo, documentation: { type: 'Hash' }
      end
    end
  end
end
