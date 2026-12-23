# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::PrometheusReader, feature_category: :database do
  let(:url) { 'http://prometheus.example.com:9090' }
  let(:clock) { [100.0] }
  let(:time) { Time.utc(2026, 12, 16, 8, 0, 0) }

  subject(:reader) { described_class.new(url, budget_seconds: 4.5) }

  def vector(*rows)
    { status: 'success', data: { resultType: 'vector', result: rows } }.to_json
  end

  def matrix(*rows)
    { status: 'success', data: { resultType: 'matrix', result: rows } }.to_json
  end

  def stub_query(response = { body: vector })
    stub_request(:get, "#{url}/api/v1/query").with(query: hash_including('query' => 'up')).to_return(response)
  end

  def failure_of_read
    reader.query('up', time: time)
  rescue Gitlab::PrometheusClient::Error => e
    reader.failure(e)
  end

  before do
    allow(Gitlab::Metrics::System).to receive(:monotonic_time) { clock.first }
  end

  describe '#query' do
    it 'returns the labels and the value of each series with a finite value' do
      stub_query(body: vector(
        { metric: { instance: 'a' }, value: [time.to_i, '2.5'] },
        { metric: { instance: 'b' }, value: [time.to_i, 'NaN'] },
        { metric: { instance: 'c' }, value: [time.to_i, '+Inf'] }
      ))

      expect(reader.query('up', time: time)).to eq([[{ 'instance' => 'a' }, 2.5]])
    end

    it 'reads at the given time' do
      request = stub_request(:get, "#{url}/api/v1/query")
        .with(query: { 'query' => 'up', 'time' => time.to_f.to_s })
        .to_return(body: vector)

      reader.query('up', time: time)

      expect(request).to have_been_requested
    end

    it 'returns no rows when Prometheus has no result' do
      stub_query(body: vector)

      expect(reader.query('up', time: time)).to eq([])
    end
  end

  describe '#query_range' do
    it 'returns the finite points of each series with whole-second timestamps', :aggregate_failures do
      request = stub_request(:get, "#{url}/api/v1/query_range")
        .with(query: { 'query' => 'up', 'start' => (time - 120).to_f.to_s, 'end' => time.to_f.to_s, 'step' => '60' })
        .to_return(body: matrix(
          { metric: { instance: 'a' }, values: [[time.to_i - 120, '1'], [time.to_i - 60, 'NaN'], [time.to_f, '3']] },
          { metric: { instance: 'b' }, values: [[time.to_i, '4']] }
        ))

      rows = reader.query_range('up', start_time: time - 120, end_time: time, step: 60)

      expect(rows).to eq([
        [{ 'instance' => 'a' }, [[time.to_i - 120, 1.0], [time.to_i, 3.0]]],
        [{ 'instance' => 'b' }, [[time.to_i, 4.0]]]
      ])
      expect(request).to have_been_requested
    end

    it 'leaves out a series that has no finite points' do
      stub_request(:get, "#{url}/api/v1/query_range").with(query: hash_including('query' => 'up'))
        .to_return(body: matrix({ metric: { instance: 'a' }, values: [[time.to_i, '+Inf'], [time.to_i + 60, 'NaN']] }))

      expect(reader.query_range('up', start_time: time, end_time: time + 60, step: 60)).to eq([])
    end
  end

  describe 'the time budget' do
    before do
      stub_query
    end

    it 'gives each read what is left of the budget as its timeout, without retries' do
      expect(Gitlab::PrometheusClient).to receive(:new).ordered
        .with(url, allow_local_requests: true, max_retries: 0, timeout: 4.5, open_timeout: 2).and_call_original
      expect(Gitlab::PrometheusClient).to receive(:new).ordered
        .with(url, allow_local_requests: true, max_retries: 0, timeout: 1.0, open_timeout: 1.0).and_call_original

      reader.query('up', time: time)
      clock[0] = 103.5
      reader.query('up', time: time)
    end

    it 'raises without a request once the budget is spent', :aggregate_failures do
      reader.query('up', time: time)
      clock[0] = 104.5

      expect { reader.query('up', time: time) }.to raise_error(described_class::BudgetExceededError)
      expect(WebMock).to have_requested(:get, "#{url}/api/v1/query").with(query: hash_including({})).once
    end

    it 'starts after the application settings load, so a slow database does not use it' do
      first_load = true
      allow(Gitlab::CurrentSettings).to receive(:current_application_settings).and_wrap_original do |original|
        clock[0] += 3 if first_load
        first_load = false
        original.call
      end

      expect(Gitlab::PrometheusClient).to receive(:new)
        .with(url, hash_including(timeout: 4.5)).twice.and_call_original

      2.times { reader.query('up', time: time) }
    end

    it 'reads a Prometheus server on a local address' do
      local = described_class.new('http://127.0.0.1:9090', budget_seconds: 4.5)
      stub_request(:get, 'http://127.0.0.1:9090/api/v1/query').with(query: hash_including({})).to_return(body: vector)

      expect(local.query('up', time: time)).to eq([])
    end
  end

  describe '#failure' do
    context 'when Prometheus rejects the query' do
      it 'reports a failed query' do
        stub_query(status: 400, body: { status: 'error', error: 'parse error' }.to_json)

        expect(failure_of_read).to eq(reason: 'prometheus_query_failed')
      end
    end

    context 'when Prometheus cannot run a query it accepted' do
      it 'reports a failed query' do
        stub_query(status: 422, body: { status: 'error', error: 'query timed out' }.to_json)

        expect(failure_of_read).to eq(reason: 'prometheus_query_failed')
      end
    end

    context 'when Prometheus asks for authentication' do
      it 'reports the refusal with its HTTP status' do
        stub_query(status: 401, body: 'Unauthorized')

        expect(failure_of_read).to eq(reason: 'prometheus_refused', http_status: 401)
      end
    end

    context 'when Prometheus answers with a body that is not JSON' do
      it 'reports a refusal without an HTTP status' do
        stub_query(status: 200, body: '<html>proxy</html>')

        expect(failure_of_read).to eq(reason: 'prometheus_refused', http_status: nil)
      end
    end

    context 'when Prometheus cannot be reached' do
      it 'reports it unreachable' do
        stub_request(:get, "#{url}/api/v1/query").with(query: hash_including({})).to_raise(Errno::ECONNREFUSED)

        expect(failure_of_read).to eq(reason: 'prometheus_unreachable')
      end
    end

    context 'when the address is not valid in a URL' do
      let(:url) { 'http://admin:secret@prometheus example:9090' }

      it 'reports it unreachable for both kinds of read', :aggregate_failures do
        expect(failure_of_read).to eq(reason: 'prometheus_unreachable')
        expect { reader.query_range('up', start_time: time - 120, end_time: time, step: 60) }
          .to raise_error(Gitlab::PrometheusClient::ConnectionError)
      end

      it 'keeps the credentials out of the error', :aggregate_failures do
        expect { reader.query('up', time: time) }.to raise_error(Gitlab::PrometheusClient::ConnectionError) do |error|
          expect(error.message).not_to include('secret')
          expect(error.cause).to be_nil
        end
      end
    end

    context 'when a read times out at the end of the budget' do
      it 'reports it too slow' do
        stub_request(:get, "#{url}/api/v1/query").with(query: hash_including({})).to_return do
          clock[0] = 104.5
          raise Net::ReadTimeout
        end

        expect(failure_of_read).to eq(reason: 'too_slow')
      end
    end

    context 'when the budget ran out before a read' do
      it 'reports it too slow' do
        stub_query
        reader.query('up', time: time)
        clock[0] = 105.0

        expect(failure_of_read).to eq(reason: 'too_slow')
      end
    end
  end
end
