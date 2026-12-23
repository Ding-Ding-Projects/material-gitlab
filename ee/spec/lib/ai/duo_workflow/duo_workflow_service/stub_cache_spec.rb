# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Ai::DuoWorkflow::DuoWorkflowService::StubCache, feature_category: :duo_agent_platform do
  let(:url) { 'example.com:443' }
  let(:stub_class) { DuoWorkflowService::DuoWorkflow::Stub }
  let(:ca_bundle) { 'ca bundle one' }

  before do
    described_class.reset!
    allow(::Gitlab::X509::Certificate).to receive(:ca_certs_bundle).and_return(ca_bundle)
    allow(GRPC::Core::ChannelCredentials).to receive(:new).and_return(:credentials)
    allow(stub_class).to receive(:new) { instance_double(stub_class) }
  end

  after do
    described_class.reset!
  end

  describe '.fetch' do
    it 'returns the same stub for the same url and secure flag' do
      first = described_class.fetch(url: url, secure: true)
      second = described_class.fetch(url: url, secure: true)

      expect(second).to be(first)
      expect(stub_class).to have_received(:new).once.with(
        url,
        :credentials,
        channel_args: described_class::CHANNEL_ARGS
      )
    end

    it 'builds a new stub for a different url' do
      first = described_class.fetch(url: url, secure: true)
      second = described_class.fetch(url: 'other.example.com:443', secure: true)

      expect(second).not_to be(first)
    end

    it 'builds a new stub for a different secure flag' do
      first = described_class.fetch(url: url, secure: true)
      second = described_class.fetch(url: url, secure: false)

      expect(second).not_to be(first)
    end

    it 'replaces the entry when the CA bundle changes' do
      first = described_class.fetch(url: url, secure: true)

      allow(::Gitlab::X509::Certificate).to receive(:ca_certs_bundle).and_return('ca bundle two')

      second = described_class.fetch(url: url, secure: true)

      expect(second).not_to be(first)
      expect(described_class.fetch(url: url, secure: true)).to be(second)
    end

    it 'uses insecure credentials when secure is false' do
      described_class.fetch(url: url, secure: false)

      expect(stub_class).to have_received(:new).with(
        url,
        :this_channel_is_insecure,
        channel_args: described_class::CHANNEL_ARGS
      )
      expect(GRPC::Core::ChannelCredentials).not_to have_received(:new)
    end

    it 'reuses the same insecure stub when secure is false or nil' do
      first = described_class.fetch(url: url, secure: false)
      second = described_class.fetch(url: url, secure: nil)

      expect(second).to be(first)
      expect(stub_class).to have_received(:new).once
    end

    it 'does not rebuild an insecure stub when the CA bundle changes' do
      first = described_class.fetch(url: url, secure: false)

      allow(::Gitlab::X509::Certificate).to receive(:ca_certs_bundle).and_return('ca bundle two')

      expect(described_class.fetch(url: url, secure: false)).to be(first)
    end

    it 'does not cache a failure to build the stub' do
      calls = 0
      allow(stub_class).to receive(:new) do
        calls += 1
        raise ArgumentError, 'boom' if calls == 1

        instance_double(stub_class)
      end

      expect { described_class.fetch(url: url, secure: true) }.to raise_error(ArgumentError, 'boom')
      expect { described_class.fetch(url: url, secure: true) }.not_to raise_error
      expect(stub_class).to have_received(:new).twice
    end

    it 'builds one stub when fetched concurrently' do
      stubs = Array.new(8) { Thread.new { described_class.fetch(url: url, secure: true) } }.map(&:value)

      expect(stubs.uniq.size).to eq(1)
      expect(stub_class).to have_received(:new).once
    end
  end

  describe '.reset!' do
    it 'forces the stub to be rebuilt' do
      first = described_class.fetch(url: url, secure: true)

      described_class.reset!

      expect(described_class.fetch(url: url, secure: true)).not_to be(first)
    end
  end
end
