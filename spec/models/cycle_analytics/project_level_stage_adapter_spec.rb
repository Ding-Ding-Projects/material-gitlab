# frozen_string_literal: true

require 'spec_helper'

RSpec.describe CycleAnalytics::ProjectLevelStageAdapter, feature_category: :value_stream_management do
  let_it_be(:stage_name) { :review } # pre-defined, default stage
  let_it_be(:merge_request) do
    create(:merge_request, :skip_diff_creation, created_at: 5.hours.ago).tap do |mr|
      mr.metrics.update!(merged_at: mr.created_at + 1.hour)
    end
  end

  let_it_be(:project) { merge_request.target_project.reload }

  let(:stage) do
    params = Gitlab::Analytics::CycleAnalytics::DefaultStages
      .find_by_name!(stage_name)
      .merge(namespace: project.project_namespace)

    Analytics::CycleAnalytics::Stage.new(params)
  end

  around do |example|
    freeze_time { example.run }
  end

  subject(:adapter) do
    described_class.new(stage, from: 1.month.ago, to: Time.zone.now, current_user: merge_request.author)
  end

  it 'calculates median' do
    expect(adapter.median).to be_within(1.hour).of(0.5)
  end

  it 'lists events' do
    expect(adapter.events.size).to eq(1)
    expect(adapter.events.first[:title]).to eq(merge_request.title)
  end

  it 'presents the data as json' do
    expect(adapter.as_json).to include({ title: 'Review', value: 1.hour })
  end
end
