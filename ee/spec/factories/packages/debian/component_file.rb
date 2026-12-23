# frozen_string_literal: true

FactoryBot.modify do
  factory :debian_project_component_file do
    trait :verification_succeeded do
      verification_checksum { 'abc' }
      verification_state do
        ::Packages::Debian::ProjectComponentFile.verification_state_value(:verification_succeeded)
      end

      after(:create) do |instance, _|
        instance.verification_failure = nil
        instance.verification_state =
          ::Packages::Debian::ProjectComponentFile.verification_state_value(:verification_started)
        instance.packages_debian_project_component_file_state.packages_debian_project_component_file = instance
        instance.verification_succeeded!
      end
    end

    trait :verification_failed do
      verification_failure { 'Could not calculate the checksum' }
      verification_state do
        ::Packages::Debian::ProjectComponentFile.verification_state_value(:verification_failed)
      end

      # Set the current Geo node to primary to avoid a foreign key violation when saving verification details.
      # The create callback resets verification to pending, so restore the trait state after creation.
      after(:create) do |instance, evaluator|
        instance.verification_failure = evaluator.verification_failure
        instance.packages_debian_project_component_file_state.packages_debian_project_component_file = instance
        instance.verification_failed!
      end
    end
  end
end
