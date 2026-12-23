# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Mcp::RequestOptions, feature_category: :mcp_server do
  using RSpec::Parameterized::TableSyntax

  subject(:options) { described_class.new(headers: headers, access_token: access_token) }

  let(:headers) { {} }
  let(:access_token) { instance_double(OauthAccessToken, scopes: %w[mcp]) }

  describe '#allowed_tools' do
    where(:value, :names) do
      nil        | nil
      ' '        | nil
      ' , , '    | nil
      'a, , b '  | %w[a b]
    end

    with_them do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Tools' => value } }

      it 'returns the nonblank tool names or nil' do
        expect(options.allowed_tools).to eq(names)
      end
    end
  end

  describe '#allowed_toolsets' do
    it 'uses the default toolsets when neither header selects tools' do
      expect(options.allowed_toolsets).to eq(Mcp::Tools::Toolsets.defaults)
    end

    context 'with only named tools' do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Tools' => 'get_issue' } }

      it 'does not add the default toolsets' do
        expect(options.allowed_toolsets).to be_nil
      end
    end

    context 'with a toolset selection' do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'ci,wikis' } }

      it 'parses the selected toolsets only once' do
        expect(Mcp::Tools::Toolsets).to receive(:parse).once.and_call_original

        2.times { expect(options.allowed_toolsets).to eq(%w[ci wikis]) }
      end
    end

    context 'with all toolsets' do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'all' } }

      it 'includes every toolset' do
        expect(options.allowed_toolsets).to eq(Mcp::Tools::Toolsets::ALL.map(&:to_s))
      end
    end
  end

  describe '#toolset_selection' do
    where(:value, :source, :names) do
      nil           | 'default'  | []
      'all'         | 'all'      | []
      'wikis,ci,ci' | 'explicit' | %w[ci wikis]
    end

    with_them do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => value } }

      it 'reports the selection source and distinct names in order' do
        expect(options.toolset_selection).to eq(source: source, names: names)
      end
    end
  end

  describe '#tool_name_prefix' do
    where(:value, :prefix) do
      ' '        | nil
      'gitlab_'  | 'gitlab_'
      ('a' * 33) | ('a' * 32)
    end

    with_them do
      let(:headers) { { 'X-Gitlab-Mcp-Server-Tool-Name-Prefix' => value } }

      it 'returns at most 32 characters for a nonblank prefix' do
        expect(options.tool_name_prefix).to eq(prefix)
      end
    end
  end

  describe '#read_only?' do
    let(:headers) { { 'X-Gitlab-Mcp-Server-Read-Only' => value } }

    where(:value, :expected) do
      nil            | false
      'true'         | true
      'TRUE'         | true
      ' TrUe '       | true
      'false'        | false
      'FALSE'        | false
      " \tFaLsE\t "  | false
    end

    with_them do
      it 'accepts true or false regardless of case and whitespace' do
        expect(options.read_only?).to be(expected)
      end
    end

    where(:value) { ['', ' ', '1', 'yes', 'on', 'true,false', 'tru'] }

    with_them do
      it 'rejects an invalid value' do
        expect { options.read_only? }
          .to raise_error(ArgumentError, 'X-Gitlab-Mcp-Server-Read-Only must be true or false')
      end
    end
  end

  describe '#include_named_unlisted?' do
    it 'excludes unlisted tools for an MCP token' do
      expect(options.include_named_unlisted?).to be(false)
    end

    context 'with the ai_workflows scope' do
      let(:access_token) { instance_double(OauthAccessToken, scopes: %w[mcp ai_workflows]) }

      it 'includes explicitly named unlisted tools' do
        expect(options.include_named_unlisted?).to be(true)
      end
    end
  end

  context 'with unknown toolsets' do
    let(:logger) { instance_double(Gitlab::Mcp::Logger, warn: nil) }

    before do
      allow(Gitlab::Mcp::Logger).to receive(:build).and_return(logger)
    end

    context 'when every toolset is unknown' do
      let(:headers) do
        { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'bogus', 'X-Gitlab-Mcp-Server-Read-Only' => 'true' }
      end

      it 'reads read-only mode without parsing toolsets' do
        expect(options.read_only?).to be(true)
        expect(logger).not_to have_received(:warn)
      end

      it 'rejects the name in both toolset readers and records it once', :aggregate_failures do
        expect { options.allowed_toolsets }.to raise_error(ArgumentError, /Unknown toolsets: bogus\./)
        expect { options.toolset_selection }.to raise_error(ArgumentError, /Unknown toolsets: bogus\./)
        expect(logger).to have_received(:warn).with(
          message: 'Ignoring unknown MCP toolsets', names: ['bogus']).once
      end
    end

    context 'with a mix of known and unknown toolsets' do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => ' CI , bogus , ci , nope ' } }

      it 'keeps the recognized names and warns once', :aggregate_failures do
        expect(options.allowed_toolsets).to eq(%w[ci ci])
        expect(options.toolset_selection).to eq(source: 'explicit', names: %w[ci])
        expect(logger).to have_received(:warn).with(
          message: 'Ignoring unknown MCP toolsets', names: %w[bogus nope]).once
      end
    end

    context 'when all accompanies an unknown toolset' do
      let(:headers) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'all,bogus' } }

      it 'selects every toolset and warns once', :aggregate_failures do
        expect(options.allowed_toolsets).to eq(Mcp::Tools::Toolsets::ALL.map(&:to_s))
        expect(options.toolset_selection).to eq(source: 'all', names: [])
        expect(logger).to have_received(:warn).with(
          message: 'Ignoring unknown MCP toolsets', names: ['bogus']).once
      end
    end
  end

  context 'with an invalid read-only header' do
    let(:headers) do
      { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'ci', 'X-Gitlab-Mcp-Server-Read-Only' => 'yes' }
    end

    it 'reads toolsets without parsing read-only mode' do
      expect(options.allowed_toolsets).to eq(%w[ci])
    end
  end
end
