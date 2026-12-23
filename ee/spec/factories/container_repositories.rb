# frozen_string_literal: true

FactoryBot.modify do
  factory :container_repository do
    trait :verification_succeeded do
      verification_checksum { 'abc' }
      verification_state { ::ContainerRepository.verification_state_value(:verification_succeeded) }

      # Set the current Geo node to primary to avoid a foreign key violation when saving verification details.
      # The create callback resets verification to pending, so restore the trait state after creation.
      after(:create) do |instance, _|
        instance.verification_failure = nil
        instance.verification_state = ::ContainerRepository.verification_state_value(:verification_started)
        instance.verification_succeeded!
      end
    end

    trait :verification_failed do
      verification_failure { 'Could not calculate the checksum' }
      verification_state { ::ContainerRepository.verification_state_value(:verification_failed) }

      # Set the current Geo node to primary to avoid a foreign key violation when saving verification details.
      # The create callback resets verification to pending, so restore the trait state after creation.
      after(:create) do |instance, evaluator|
        instance.verification_failure = evaluator.verification_failure
        instance.verification_failed!
      end
    end
  end
end
