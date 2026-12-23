# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Reports::LicenseScanning::ReportsComparer, feature_category: :software_composition_analysis do
  let(:report_1) { build :ci_reports_license_scanning_report, :report_1 }
  let(:report_2) { build :ci_reports_license_scanning_report, :report_2 }
  let(:report_comparer) { described_class.new(report_1, report_2) }

  before do
    report_1.add_license(id: nil, name: 'BSD').add_dependency(name: 'Library1')
    report_2.add_license(id: nil, name: 'bsd').add_dependency(name: 'Library1')
  end

  def names_from(licenses)
    licenses.map(&:name)
  end

  describe '#new_licenses' do
    subject(:new_licenses) { report_comparer.new_licenses }

    it { expect(names_from(new_licenses)).to contain_exactly('Apache 2.0') }
  end

  describe '#existing_licenses' do
    subject(:existing_licenses) { report_comparer.existing_licenses }

    it { expect(names_from(existing_licenses)).to contain_exactly('MIT', 'BSD') }
  end

  describe '#removed_licenses' do
    subject(:removed_licenses) { report_comparer.removed_licenses }

    it { expect(names_from(removed_licenses)).to contain_exactly('WTFPL') }
  end
end
