# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'labkit_rate_limit_rules initializer', feature_category: :rate_limiting do
  it 'sets the Gitlab rule store for every limiter' do
    expect(Labkit::RateLimit.config.rule_store).to be_a(Gitlab::RateLimit::RuleStore)
  end
end
