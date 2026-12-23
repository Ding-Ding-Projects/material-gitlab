# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::SecretDetection::Remediation::Strategies, feature_category: :secret_detection do
  describe '.all' do
    it 'registers the personal access token strategy in a frozen list', :aggregate_failures do
      expect(described_class.all).to eq([described_class::PersonalAccessToken])
      expect(described_class.all).to be_frozen
    end

    it 'only registers strategies implementing the base contract' do
      expect(described_class.all).to all(be < described_class::Base)
    end
  end

  describe Security::SecretDetection::Remediation::Strategies::Base do
    subject(:strategy) { described_class.new(build_stubbed(:project), build_stubbed(:user)) }

    it 'requires strategies to implement the token-kind-specific steps', :aggregate_failures do
      expect { strategy.resolve(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.precheck(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.rotate(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.replacement_value(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.replacement_name(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.revoke(nil) }.to raise_error(Gitlab::AbstractMethodError)
      expect { strategy.replacement_log_fields(nil) }.to raise_error(Gitlab::AbstractMethodError)
    end

    it 'has no telemetry property by default' do
      expect(strategy.telemetry_property(nil)).to be_nil
    end
  end
end
