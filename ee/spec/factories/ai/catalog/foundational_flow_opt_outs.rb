# frozen_string_literal: true

FactoryBot.define do
  factory :ai_catalog_foundational_flow_opt_out, class: 'Ai::Catalog::FoundationalFlowOptOut' do
    project
    catalog_item { association :ai_catalog_item, :with_foundational_flow_reference }
  end
end
