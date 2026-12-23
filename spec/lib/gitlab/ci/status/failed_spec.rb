# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Failed, feature_category: :continuous_integration do
  subject(:status) do
    described_class.new(instance_double(Ci::Build), instance_double(User))
  end

  describe '#text' do
    it { expect(status.text).to eq 'Failed' }
  end

  describe '#label' do
    it { expect(status.label).to eq 'failed' }
  end

  describe '#icon' do
    it { expect(status.icon).to eq 'status_failed' }
  end

  describe '#favicon' do
    it { expect(status.favicon).to eq 'favicon_status_failed' }
  end

  describe '#group' do
    it { expect(status.group).to eq 'failed' }
  end

  describe '#details_path' do
    it { expect(status.details_path).to be_nil }
  end
end
