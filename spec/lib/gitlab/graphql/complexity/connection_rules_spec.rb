# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::ConnectionRules, feature_category: :api do
  using RSpec::Parameterized::TableSyntax

  describe 'CURRENT' do
    it 'multiplies the page size by the multiplier, as today\'s rules do' do
      expect(described_class::CURRENT.increment(29, 0.01)).to eq(29 * 0.01)
    end
  end

  describe 'Linear' do
    let(:rule) { described_class::Linear.new(0.05) }

    where(:per_item, :page_size, :multiplier, :increment) do
      0.05   | 20  | 0.01 | 1.0
      0.05   | 20  | 0.05 | 5.0
      1      | 100 | 0.01 | 100.0
      0.0025 | 100 | 0.01 | 0.25
    end

    with_them do
      it 'grows with the page size, scaled by the multiplier relative to the default' do
        expect(described_class::Linear.new(per_item).increment(page_size, multiplier))
          .to be_within(1e-9).of(increment)
      end
    end

    it 'adds nothing for a resolver that opts out with a multiplier of 0' do
      expect(rule.increment(100, 0.0)).to eq(0)
    end

    it 'adds nothing for a page size below 1, such as a negative first', :aggregate_failures do
      expect(rule.increment(0, 0.01)).to eq(0)
      expect(rule.increment(-100_000, 0.01)).to eq(0)
    end

    it 'is frozen' do
      expect(rule).to be_frozen
    end
  end
end
