# frozen_string_literal: true

require 'fast_spec_helper'
require 'prometheus/client'

RSpec.describe Gitlab::Graphql::Subscriptions::UpdateDurations, feature_category: :api do
  describe '.measure' do
    let(:histogram) { instance_double(Prometheus::Client::Histogram, observe: nil) }

    before do
      described_class.instance_variable_set(:@histogram, nil)
      allow(Gitlab::Metrics).to receive(:histogram).and_return(histogram)
      allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(10.0, 10.25)
    end

    after do
      described_class.instance_variable_set(:@histogram, nil)
    end

    it 'observes a sent update under the snake_case subscription name, and returns the result', :aggregate_failures do
      expect(described_class.measure('ciPipelineStatusesUpdated', :none) { :result }).to eq(:result)

      expect(Gitlab::Metrics).to have_received(:histogram)
        .with(:gitlab_graphql_subscription_update_duration_seconds, an_instance_of(String), {},
          described_class::BUCKETS)
      expect(histogram).to have_received(:observe)
        .with({ subscription: 'ci_pipeline_statuses_updated', coalescing: 'none', outcome: 'sent' }, 0.25)
    end

    it 'observes a skipped update with how it ran' do
      described_class.measure('ciPipelineStatusesUpdated', :flushed) { nil }

      expect(histogram).to have_received(:observe)
        .with({ subscription: 'ci_pipeline_statuses_updated', coalescing: 'flushed', outcome: 'skipped' }, 0.25)
    end

    it 'observes an update that raises as failed, and raises again', :aggregate_failures do
      expect { described_class.measure('ciPipelineStatusesUpdated', :run) { raise ArgumentError } }
        .to raise_error(ArgumentError)

      expect(histogram).to have_received(:observe)
        .with({ subscription: 'ci_pipeline_statuses_updated', coalescing: 'run', outcome: 'failed' }, 0.25)
    end
  end
end
