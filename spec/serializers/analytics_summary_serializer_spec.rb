# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AnalyticsSummarySerializer, feature_category: :value_stream_management do
  subject(:json) do
    described_class.new.represent(resource)
  end

  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }

  let(:resource) do
    Gitlab::CycleAnalytics::Summary::Issue
      .new(project: double, options: { from: 1.day.ago }, current_user: user)
  end

  before do
    allow_next_instance_of(Gitlab::CycleAnalytics::Summary::Issue) do |instance|
      allow(instance).to receive(:value).and_return(1.12)
    end
  end

  it 'generates payload for single object' do
    expect(json).to be_kind_of Hash
  end

  it 'contains important elements of AnalyticsStage' do
    expect(json).to include(:title, :value)
  end

  it 'does not include unit' do
    expect(json).not_to include(:unit)
  end

  context 'when representing with unit' do
    let(:resource) do
      Gitlab::CycleAnalytics::Summary::DeploymentFrequency
        .new(deployments: 10, options: { from: 1.day.ago }, project: project)
    end

    subject(:json) { described_class.new.represent(resource, with_unit: true) }

    it 'contains unit' do
      expect(json).to include(:unit)
    end
  end
end
