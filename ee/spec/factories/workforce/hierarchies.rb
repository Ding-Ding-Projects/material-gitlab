# frozen_string_literal: true

FactoryBot.define do
  factory :workforce_hierarchy, class: 'Workforce::Hierarchy' do
    # The tenant is the root group on GitLab.com and the organization everywhere else.
    association :group, factory: :group, strategy: :create
    integration { association(:workday_integration, group: group) }

    trait :instance_level do
      group { nil }
      organization { association(:common_organization) }
      integration { association(:workday_integration, :instance, group: nil, organization: organization) }
    end
  end
end
