# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::AgentPlanVersionContentUploader, feature_category: :team_planning do
  let_it_be(:version) { create(:work_item_agent_plan_version) }

  subject(:uploader) { described_class.new(version) }

  it_behaves_like "builds correct paths",
    store_dir: %r{\A\h{2}/\h{2}/\h{64}/work_item_agent_plans/\d+/versions/\d+\z},
    cache_dir: %r{/agent_plan_content/tmp/cache\z},
    work_dir: %r{/agent_plan_content/tmp/work\z}

  it 'stores each version of a plan in its own directory' do
    other_version = create(:work_item_agent_plan_version, agent_plan: version.agent_plan)

    expect(uploader.store_dir.to_s).not_to eq(described_class.new(other_version).store_dir.to_s)
  end
end
