# frozen_string_literal: true

FactoryBot.modify do
  factory :nuget_symbol do
    trait :verification_succeeded do
      verification_checksum { 'abc' }
      verification_state { ::Packages::Nuget::Symbol.verification_state_value(:verification_succeeded) }

      after(:create) do |instance, _|
        instance.verification_failure = nil
        instance.verification_state = ::Packages::Nuget::Symbol.verification_state_value(:verification_started)
        instance.packages_nuget_symbol_state.packages_nuget_symbol = instance
        instance.verification_succeeded!
      end
    end

    trait :verification_failed do
      verification_failure { 'Could not calculate the checksum' }
      verification_state { ::Packages::Nuget::Symbol.verification_state_value(:verification_failed) }

      # Set the current Geo node to primary to avoid a foreign key violation when saving verification details.
      # The create callback resets verification to pending, so restore the trait state after creation.
      after(:create) do |instance, evaluator|
        instance.verification_failure = evaluator.verification_failure
        instance.packages_nuget_symbol_state.packages_nuget_symbol = instance
        instance.verification_failed!
      end
    end
  end
end
