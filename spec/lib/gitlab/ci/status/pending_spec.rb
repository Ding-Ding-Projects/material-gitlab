# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Pending, feature_category: :continuous_integration do
  subject(:status) { described_class.new(instance_double(Ci::Build), instance_double(User)) }

  describe '#text' do
    it { expect(status.text).to eq 'Pending' }
  end

  describe '#label' do
    it { expect(status.label).to eq 'pending' }
  end

  describe '#icon' do
    it { expect(status.icon).to eq 'status_pending' }
  end

  describe '#favicon' do
    it { expect(status.favicon).to eq 'favicon_status_pending' }
  end

  describe '#group' do
    it { expect(status.group).to eq 'pending' }
  end

  describe '#details_path' do
    it { expect(status.details_path).to be_nil }
  end
end
