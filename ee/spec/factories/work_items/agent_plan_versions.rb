# frozen_string_literal: true

FactoryBot.define do
  factory :work_item_agent_plan_version, class: 'WorkItems::AgentPlanVersion' do
    agent_plan { association(:work_item_agent_plan) }
    content { 'Sample agent plan version content' }
  end
end
