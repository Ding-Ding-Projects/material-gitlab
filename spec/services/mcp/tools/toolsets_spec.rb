# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Toolsets, feature_category: :mcp_server do
  using RSpec::Parameterized::TableSyntax

  let(:logger) { instance_double(Gitlab::Mcp::Logger, warn: nil) }

  before do
    allow(Gitlab::Mcp::Logger).to receive(:build).and_return(logger)
  end

  describe '.parse' do
    subject(:parse) { described_class.parse(header_value) }

    context 'when the header is absent' do
      let(:header_value) { nil }

      it { is_expected.to be_nil }
    end

    context 'when the header is empty' do
      let(:header_value) { '' }

      it { is_expected.to be_nil }
    end

    context 'when the header holds only separators' do
      let(:header_value) { ' , , ' }

      it 'returns nil so callers fall back to the defaults' do
        expect(parse).to be_nil
      end
    end

    context 'with a single valid toolset' do
      let(:header_value) { 'ci' }

      it { is_expected.to eq(%w[ci]) }
    end

    context 'with several valid toolsets' do
      let(:header_value) { 'ci,wikis' }

      it { is_expected.to eq(%w[ci wikis]) }
    end

    context 'with surrounding whitespace' do
      let(:header_value) { '  ci , wikis  ' }

      it 'strips each name' do
        expect(parse).to eq(%w[ci wikis])
      end
    end

    context 'with mixed-case names' do
      let(:header_value) { 'CI,Wikis' }

      it 'matches names case-insensitively' do
        expect(parse).to eq(%w[ci wikis])
      end
    end

    context 'with an uppercase "all"' do
      let(:header_value) { 'ALL' }

      it 'returns every toolset' do
        expect(parse).to match_array(described_class::ALL.map(&:to_s))
      end
    end

    context 'with a repeated name' do
      let(:header_value) { 'ci,ci' }

      it 'keeps the duplicate for the caller to collapse' do
        expect(parse).to eq(%w[ci ci])
      end
    end

    context 'with the "all" pseudo-value' do
      let(:header_value) { 'all' }

      it 'returns every toolset' do
        expect(parse).to match_array(described_class::ALL.map(&:to_s))
      end
    end

    context 'when "all" is combined with a valid toolset' do
      let(:header_value) { 'all,ci' }

      it 'returns every toolset' do
        expect(parse).to match_array(described_class::ALL.map(&:to_s))
      end
    end

    context 'with an unknown toolset' do
      let(:header_value) { 'bogus' }

      it 'rejects unknown-only selections and names the valid toolsets' do
        expect { parse }.to raise_error(ArgumentError,
          "Unknown toolsets: bogus. Valid toolsets: #{described_class::ALL.map(&:to_s).join(', ')}")
      end
    end

    context 'when every name is unknown' do
      let(:header_value) { 'bogus,nope,bogus' }

      it 'rejects the header and lists each unknown name once' do
        expect { parse }.to raise_error(ArgumentError, /Unknown toolsets: bogus, nope\./)
      end
    end

    context 'when an unknown toolset accompanies a valid one' do
      let(:header_value) { 'ci,bogus' }

      it 'preserves the recognized name' do
        expect(parse).to eq(%w[ci])
      end
    end

    context 'with whitespace, case, and a repeated unknown name' do
      let(:header_value) { ' CI , Bogus , ci , bogus ' }

      it 'downcases recognized names and drops the unknown name' do
        expect(parse).to eq(%w[ci ci])
      end
    end

    context 'when several unknown names accompany a valid one' do
      let(:header_value) { 'ci,nope,bogus' }

      it 'preserves the recognized name' do
        expect(parse).to eq(%w[ci])
      end
    end

    context 'when an unknown toolset accompanies "all"' do
      let(:header_value) { 'all,bogus' }

      it 'returns every toolset' do
        expect(parse).to match_array(described_class::ALL.map(&:to_s))
      end
    end

    context 'when the header is only separators and an unknown name' do
      let(:header_value) { ' , bogus , ' }

      it 'rejects the header' do
        expect { parse }.to raise_error(ArgumentError, /Unknown toolsets: bogus\./)
      end
    end
  end

  describe '.selection' do
    subject(:selection) { described_class.selection(header_value) }

    where(:header_value, :expected) do
      nil                     | { source: 'default', names: [] }
      ''                      | { source: 'default', names: [] }
      ' , , '                 | { source: 'default', names: [] }
      'all'                   | { source: 'all', names: [] }
      'ALL'                   | { source: 'all', names: [] }
      'all,ci'                | { source: 'all', names: [] }
      'all,bogus'             | { source: 'all', names: [] }
      'ci,bogus'              | { source: 'explicit', names: %w[ci] }
      ' CI , Bogus , ci '     | { source: 'explicit', names: %w[ci] }
      'ci'                    | { source: 'explicit', names: %w[ci] }
      'CI, Wikis,wikis'       | { source: 'explicit', names: %w[ci wikis] }
      'wikis,code_security'   | { source: 'explicit', names: %w[code_security wikis] }
      'code_security,wikis'   | { source: 'explicit', names: %w[code_security wikis] }
    end

    with_them do
      it { is_expected.to eq(expected) }
    end

    it 'raises ArgumentError when every name is unknown' do
      expect { described_class.selection('bogus,nope') }
        .to raise_error(ArgumentError, /Unknown toolsets: bogus, nope\./)
    end
  end

  describe 'unknown toolset warnings' do
    it 'warns once when a recognized toolset accompanies unknown names' do
      described_class.parse('ci, Bogus ,nope,bogus')

      expect(logger).to have_received(:warn).with(
        message: 'Ignoring unknown MCP toolsets', names: %w[bogus nope]).once
    end

    it 'warns once when every name is unknown' do
      expect { described_class.parse('BOGUS,bogus') }
        .to raise_error(ArgumentError, /Unknown toolsets: bogus\./)

      expect(logger).to have_received(:warn).with(
        message: 'Ignoring unknown MCP toolsets', names: ['bogus']).once
    end

    it 'warns when "all" accompanies an unknown name' do
      described_class.parse('all,bogus')

      expect(logger).to have_received(:warn).with(
        message: 'Ignoring unknown MCP toolsets', names: ['bogus']).once
    end

    it 'does not warn when recording the selection' do
      described_class.selection('ci,bogus')

      expect(logger).not_to have_received(:warn)
    end

    it 'does not warn for a recognized toolset' do
      described_class.parse('ci')

      expect(logger).not_to have_received(:warn)
    end
  end

  describe '.defaults' do
    it 'returns the default and always-on toolsets' do
      expect(described_class.defaults)
        .to match_array((described_class::DEFAULT + described_class::ALWAYS_ON).map(&:to_s))
    end

    it 'excludes opt-in toolsets' do
      expect(described_class.defaults).not_to include(*described_class::OPT_IN.map(&:to_s))
    end
  end
end
