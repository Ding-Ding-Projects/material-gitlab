# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Reports::Metrics::ReportsComparer do
  let(:first_report) { build :ci_reports_metrics_report, :base_metrics }
  let(:second_report) { build :ci_reports_metrics_report, :head_metrics }
  let(:report_comparer) { described_class.new(first_report, second_report) }

  describe '#new_metrics' do
    subject(:new_metrics) { report_comparer.new_metrics }

    it 'reports new metrics' do
      expect(new_metrics.count).to eq 1
      expect(new_metrics.first.name).to eq 'extra_metric_name'
    end
  end

  describe '#existing_metrics' do
    subject(:existing_metrics) { report_comparer.existing_metrics }

    it 'reports existing metrics' do
      expect(existing_metrics.count).to eq 1
      expect(existing_metrics.first.name).to eq 'metric_name'
    end

    context 'when existing metric changes' do
      before do
        second_report.add_metric('metric_name', 'new_metric_value')
      end

      it 'sets previous value' do
        expect(existing_metrics.first.previous_value).to eq 'metric_value'
        expect(existing_metrics.first.value).to eq 'new_metric_value'
      end
    end
  end

  describe '#removed_metrics' do
    subject(:removed_metrics) { report_comparer.removed_metrics }

    it 'reports removed metrics' do
      expect(removed_metrics.count).to eq 1
      expect(removed_metrics.first.name).to eq 'second_metric_name'
    end
  end
end
