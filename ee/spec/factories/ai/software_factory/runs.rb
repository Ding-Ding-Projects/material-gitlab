# frozen_string_literal: true

FactoryBot.define do
  factory :ai_software_factory_run, class: 'Ai::SoftwareFactory::Run' do
    project

    trait :with_attribution do
      user
      item_version do
        Ai::Catalog::Item.software_factory_for(project)&.latest_version ||
          association(:ai_catalog_software_factory_version,
            item: association(:ai_catalog_software_factory, project: project))
      end
      factory_definition_version { 1 }
    end
  end
end
