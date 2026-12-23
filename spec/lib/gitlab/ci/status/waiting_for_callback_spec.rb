# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::WaitingForCallback, feature_category: :deployment_management do
  subject(:status) do
    described_class.new(double, double)
  end

  describe '#text' do
    it { expect(status.text).to eq 'Waiting' }
  end

  describe '#label' do
    it { expect(status.label).to eq 'waiting for callback' }
  end

  describe '#icon' do
    it { expect(status.icon).to eq 'status_pending' }
  end

  describe '#favicon' do
    it { expect(status.favicon).to eq 'favicon_status_pending' }
  end

  describe '#group' do
    it { expect(status.group).to eq 'waiting-for-callback' }
  end

  describe '#name' do
    it { expect(status.name).to eq 'WAITING_FOR_CALLBACK' }
  end

  describe '#details_path' do
    it { expect(status.details_path).to be_nil }
  end
end
