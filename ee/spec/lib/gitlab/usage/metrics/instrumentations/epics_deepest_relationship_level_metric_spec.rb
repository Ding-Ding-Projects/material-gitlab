# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Usage::Metrics::Instrumentations::EpicsDeepestRelationshipLevelMetric, feature_category: :service_ping do
  let(:expected_query) do
    'WITH RECURSIVE "base_and_descendants" AS ' \
      '((SELECT 1 AS depth, ARRAY[epics.id] AS tree_path, false AS tree_cycle, "epics".* ' \
      'FROM "epics" WHERE "epics"."parent_id" IS NULL)' \
      "\nUNION\n" \
      '(SELECT ("base_and_descendants"."depth" + 1), tree_path || "epics".id, "epics".id = ANY(tree_path), ' \
      '"epics".* FROM "epics", "base_and_descendants" WHERE "epics"."parent_id" = "base_and_descendants"."id" ' \
      'AND "base_and_descendants"."tree_cycle" = FALSE)) ' \
      'SELECT MAX("epics"."depth") FROM "base_and_descendants" AS "epics"'
  end

  it_behaves_like 'a correct instrumented metric query', { time_frame: 'all', data_source: 'database' }

  context 'when there are no epics' do
    let(:expected_value) { 0 }

    it_behaves_like 'a correct instrumented metric value', { time_frame: 'all', data_source: 'database' }
  end

  context 'when the query raises an error' do
    let(:metric) { described_class.new(time_frame: 'all', data_source: 'database') }

    it 'returns the fallback value' do
      allow(Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)
      allow(metric).to receive(:relation).and_raise(ActiveRecord::StatementInvalid)

      expect(metric.value).to eq(-1)
    end
  end

  context 'with epic hierarchies across groups' do
    before_all do
      group_1 = create(:group)
      group_2 = create(:group)

      create(:epic, group: group_1)

      group_1_epic_1 = create(:epic, group: group_1)
      create(:epic, group: group_1, parent: group_1_epic_1)

      group_2_epic_1 = create(:epic, group: group_2)
      group_2_epic_2 = create(:epic, group: group_2, parent: group_2_epic_1)
      create(:epic, group: group_2, parent: group_2_epic_2)
    end

    let(:expected_value) { 3 }

    it_behaves_like 'a correct instrumented metric value', { time_frame: 'all', data_source: 'database' }
    it_behaves_like 'a correct instrumented database query execution value',
      { time_frame: 'all', data_source: 'database' }
  end
end
