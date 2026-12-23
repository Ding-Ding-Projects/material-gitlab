# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelSelection::BaseUpdateAllowlistService, feature_category: :model_selection do
  describe '#audit_scope' do
    it 'raises an abstract method error' do
      service = described_class.new(
        user: build_stubbed(:user), feature: :duo_agent_platform_agentic_chat, enabled: true, model_refs: []
      )

      expect { service.send(:audit_scope) }.to raise_error(::Gitlab::AbstractMethodError)
    end
  end
end
