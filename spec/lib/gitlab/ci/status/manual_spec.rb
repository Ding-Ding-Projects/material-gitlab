# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Manual, feature_category: :continuous_integration do
  subject(:status) { described_class.new(instance_double(Ci::Build), instance_double(User)) }

  describe '#text' do
    it { expect(status.text).to eq 'Manual' }
  end

  describe '#label' do
    it { expect(status.label).to eq 'manual action' }
  end

  describe '#icon' do
    it { expect(status.icon).to eq 'status_manual' }
  end

  describe '#favicon' do
    it { expect(status.favicon).to eq 'favicon_status_manual' }
  end

  describe '#group' do
    it { expect(status.group).to eq 'manual' }
  end
end
