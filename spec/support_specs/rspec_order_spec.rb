# frozen_string_literal: true

require 'fast_spec_helper'
require 'stringio'

RSpec.describe Support::RspecOrder::RSpecFormatter, feature_category: :tooling do # rubocop:disable RSpec/SpecFilePathFormat -- support_specs is the conventional location for specs testing spec/support files
  let(:output) { StringIO.new }

  describe '#print_seed' do
    let(:formatter) { described_class.new(output) }

    before do
      allow(RSpec.configuration).to receive_messages(seed: 1234, seed_used?: seed_used)
    end

    context 'when RSpec does not print the seed itself' do
      let(:seed_used) { false }

      it 'prints the seed' do
        formatter.print_seed

        expect(output.string).to eq("Randomized with seed 1234\n")
      end
    end

    context 'when RSpec prints the seed itself' do
      let(:seed_used) { true }

      it 'does not print the seed again' do
        formatter.print_seed

        expect(output.string).to be_empty
      end
    end
  end

  describe '.add_formatter_to' do
    let(:config) { RSpec::Core::Configuration.new }

    context 'with the documentation formatter' do
      before do
        config.add_formatter 'documentation', output
      end

      it 'adds and returns the formatter writing to the same output' do
        formatter = described_class.add_formatter_to(config)

        expect(formatter).to be_a(described_class)
        expect(formatter.output).to be(output)
        expect(config.formatters).to include(formatter)
      end
    end

    context 'without the documentation formatter' do
      before do
        config.add_formatter 'progress', output
      end

      it 'does not add the formatter' do
        expect(described_class.add_formatter_to(config)).to be_nil
        expect(config.formatters).not_to include(an_instance_of(described_class))
      end
    end
  end
end
