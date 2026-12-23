# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::PrometheusSource, feature_category: :database do
  describe '.find' do
    let(:prometheus_enabled) { true }
    let(:prometheus_uri) { 'http://prometheus.example.com:9090' }
    let(:consul_address) { '10.0.0.5:9090' }

    before do
      allow(Gitlab::Prometheus::Internal).to receive_messages(prometheus_enabled?: prometheus_enabled,
        uri: prometheus_uri)
      allow(Gitlab::Consul::Internal).to receive(:discover_prometheus_server_address)
        .with(normalize_address: true).and_return(consul_address)
    end

    context 'when gitlab.yml has a Prometheus server' do
      it 'reads it without asking Consul', :aggregate_failures do
        source = described_class.find(consul_discovery: true)

        expect([source.url, source.kind]).to eq(['http://prometheus.example.com:9090', 'gitlab_yml'])
        expect(Gitlab::Consul::Internal).not_to have_received(:discover_prometheus_server_address)
      end
    end

    context 'when gitlab.yml enables Prometheus with a blank address' do
      let(:prometheus_uri) { '' }

      it 'finds none and does not fall back to Consul', :aggregate_failures do
        expect(described_class.find(consul_discovery: true)).to be_nil
        expect(Gitlab::Consul::Internal).not_to have_received(:discover_prometheus_server_address)
      end
    end

    context 'when gitlab.yml has no Prometheus server' do
      let(:prometheus_enabled) { false }

      it 'reads the one Consul registers' do
        source = described_class.find(consul_discovery: true)

        expect([source.url, source.kind]).to eq(['http://10.0.0.5:9090', 'consul'])
      end

      it 'does not ask Consul when the caller does not allow it', :aggregate_failures do
        expect(described_class.find(consul_discovery: false)).to be_nil
        expect(Gitlab::Consul::Internal).not_to have_received(:discover_prometheus_server_address)
      end

      context 'when Consul has no Prometheus server' do
        let(:consul_address) { nil }

        it 'finds none' do
          expect(described_class.find(consul_discovery: true)).to be_nil
        end
      end

      context 'when the Consul lookup fails' do
        before do
          allow(Gitlab::Consul::Internal).to receive(:discover_prometheus_server_address)
            .and_raise(Gitlab::Consul::Internal::SocketError)
        end

        it 'raises' do
          expect { described_class.find(consul_discovery: true) }.to raise_error(Gitlab::Consul::Internal::SocketError)
        end
      end

      context 'when the Consul API address is not a valid URL' do
        before do
          stub_config(consul: { api_url: 'http://::1:8500' })
          allow(Gitlab::Consul::Internal).to receive(:discover_prometheus_server_address).and_call_original
        end

        it 'raises a Consul error' do
          expect { described_class.find(consul_discovery: true) }.to raise_error(Gitlab::Consul::Internal::Error)
        end
      end
    end
  end

  describe '#to_h' do
    before do
      allow(Socket).to receive(:gethostname).and_return('rails-1')
    end

    it 'masks credentials in the address and names the node that read it' do
      source = described_class.new('http://admin:secret@prometheus.example.com:9090', described_class::GITLAB_YML)

      expect(source.to_h).to eq(
        kind: 'gitlab_yml',
        url: 'http://*****:*****@prometheus.example.com:9090',
        hostname: 'rails-1'
      )
    end

    it 'masks credentials in an address that is not valid in a URL' do
      source = described_class.new('http://admin:secret@prometheus example:9090', described_class::CONSUL)

      expect(source.to_h[:url]).to eq('http://*****:*****@prometheus example:9090')
    end
  end
end
