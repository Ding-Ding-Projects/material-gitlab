# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::DapFactory::TriggersBuildType, feature_category: :dap_triggers do
  include GraphqlHelpers

  specify { expect(described_class.graphql_name).to eq('DapFactoryTriggersBuild') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:status, :version, :finished_at, :retrying, :message, :failures)
  end

  describe '#message' do
    it 'returns the expected message for each saved reason', :aggregate_failures do
      expected_messages = {
        Ai::DapFactory::ReconcileResult::NO_USER =>
          s_('DapSoftwareFactory|The user who started the trigger build no longer exists.'),
        Ai::DapFactory::ReconcileResult::NO_CONFIGURATION =>
          s_('DapSoftwareFactory|The Software Factory version could not be read. Publish it again.'),
        Ai::DapFactory::ReconcileResult::RETRIES_EXHAUSTED =>
          s_('DapSoftwareFactory|The triggers could not be built after several attempts.'),
        Ai::DapFactory::ReconcileResult::UNAVAILABLE =>
          s_('DapSoftwareFactory|The Software Factory is not available for this project. No triggers were changed.'),
        Ai::DapFactory::ReconcileResult::FORBIDDEN =>
          s_('DapSoftwareFactory|The user cannot manage flow triggers. No triggers were changed.')
      }

      expect(expected_messages.keys).to match_array(Ai::DapFactory::ReconcileResult::REASONS)

      expected_messages.each do |reason, message|
        expect(resolve_field(:message, failed(reason))).to eq(message)
      end
    end

    it 'has a generic message for a reason it does not know, or none', :aggregate_failures do
      generic = s_('DapSoftwareFactory|The triggers could not be built.')

      expect(resolve_field(:message, failed('bogus'))).to eq(generic)
      expect(resolve_field(:message, failed(nil))).to eq(generic)
    end

    it 'is nil unless the triggers build failed' do
      result = ::Ai::DapFactory::ReconcileResult.new(status: 'partial', version: nil)

      expect(resolve_field(:message, result)).to be_nil
    end

    def failed(reason)
      ::Ai::DapFactory::ReconcileResult.new(status: 'failed', version: nil, reason: reason)
    end
  end
end
