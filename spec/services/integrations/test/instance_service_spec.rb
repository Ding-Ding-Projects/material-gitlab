# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Integrations::Test::InstanceService, feature_category: :integrations do
  describe '#execute' do
    let(:integration) { build(:asana_integration, :instance) }
    let(:user) { build_stubbed(:admin) }
    let(:event) { nil }

    subject(:test_service) { described_class.new(integration, user, event).execute }

    it 'tests the integration without sample data' do
      success_result = { success: true, result: {} }

      expect(integration).to receive(:test).with(nil).and_return(success_result)
      expect(test_service).to eq(success_result)
    end

    context 'with an event' do
      let(:event) { 'push' }

      it 'returns an error' do
        expect(integration).not_to receive(:test)

        expect(test_service).to include(status: :error, message: 'Testing not available for this event')
      end
    end
  end
end
