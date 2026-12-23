# frozen_string_literal: true

require 'fast_spec_helper'
require 'rspec-parameterized'

RSpec.describe Gitlab::PerformanceBar::WithTopLevelWarnings do
  using RSpec::Parameterized::TableSyntax

  subject(:mod) { Module.new }

  before do
    mod.singleton_class.prepend(described_class)
  end

  describe '#has_warnings?' do
    where(:has_warnings, :results) do
      false | { data: {} }
      false | { data: { gitaly: { warnings: [] } } }
      true  | { data: { gitaly: { warnings: [1] } } }
      true  | { data: { gitaly: { warnings: [] }, redis: { warnings: [1] } } }
    end

    with_them do
      it 'returns whether any entry in the results data has warnings' do
        expect(mod.has_warnings?(results)).to eq(has_warnings)
      end
    end
  end
end
