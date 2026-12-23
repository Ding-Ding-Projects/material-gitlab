# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Reports::TestSuiteSummary do
  let(:build_report_result_1) { build(:ci_build_report_result) }
  let(:build_report_result_2) { build(:ci_build_report_result, :with_junit_success) }
  let(:test_suite_summary) { described_class.new([build_report_result_1, build_report_result_2]) }

  describe '#name' do
    subject(:name) { test_suite_summary.name }

    context 'when test suite summary has several build report results' do
      it 'returns the suite name' do
        expect(name).to eq("rspec")
      end
    end
  end

  describe '#build_ids' do
    subject(:build_ids) { test_suite_summary.build_ids }

    context 'when test suite summary has several build report results' do
      it 'returns the build ids' do
        expect(build_ids).to contain_exactly(build_report_result_1.build_id, build_report_result_2.build_id)
      end
    end
  end

  describe '#total_time' do
    subject(:total_time) { test_suite_summary.total_time }

    context 'when test suite summary has several build report results' do
      it 'returns the total time' do
        expect(total_time).to eq(0.84)
      end
    end
  end

  describe '#success_count' do
    subject(:success_count) { test_suite_summary.success_count }

    context 'when test suite summary has several build report results' do
      it 'returns the total success' do
        expect(success_count).to eq(2)
      end
    end
  end

  describe '#failed_count' do
    subject(:failed_count) { test_suite_summary.failed_count }

    context 'when test suite summary has several build report results' do
      it 'returns the total failed' do
        expect(failed_count).to eq(0)
      end
    end
  end

  describe '#error_count' do
    subject(:error_count) { test_suite_summary.error_count }

    context 'when test suite summary has several build report results' do
      it 'returns the total errored' do
        expect(error_count).to eq(2)
      end
    end
  end

  describe '#skipped_count' do
    subject(:skipped_count) { test_suite_summary.skipped_count }

    context 'when test suite summary has several build report results' do
      it 'returns the total skipped' do
        expect(skipped_count).to eq(0)
      end
    end
  end

  describe '#total_count' do
    subject(:total_count) { test_suite_summary.total_count }

    context 'when test suite summary has several build report results' do
      it 'returns the total count' do
        expect(total_count).to eq(4)
      end
    end
  end

  describe '#suite_error' do
    subject(:suite_error) { test_suite_summary.suite_error }

    context 'when there are no build report results with suite errors' do
      it { is_expected.to be_nil }
    end

    context 'when there are build report results with suite errors' do
      let(:build_report_result_1) do
        build(
          :ci_build_report_result,
          :with_junit_suite_error,
          test_suite_name: 'karma',
          test_suite_error: 'karma parsing error'
        )
      end

      let(:build_report_result_2) do
        build(
          :ci_build_report_result,
          :with_junit_suite_error,
          test_suite_name: 'karma',
          test_suite_error: 'another karma parsing error'
        )
      end

      it 'includes the first suite error from the collection of build report results' do
        expect(suite_error).to eq('karma parsing error')
      end
    end
  end

  describe '#to_h' do
    subject(:hash) { test_suite_summary.to_h }

    context 'when test suite summary has several build report results' do
      it 'returns the total as a hash' do
        expect(hash).to include(:time, :count, :success, :failed, :skipped, :error, :suite_error)
      end
    end
  end
end
