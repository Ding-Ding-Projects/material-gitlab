# frozen_string_literal: true

module Integrations
  module Test
    # An instance-level integration has no project or group to build sample event data from.
    class InstanceService < Integrations::Test::BaseService
      private

      def data; end
    end
  end
end
