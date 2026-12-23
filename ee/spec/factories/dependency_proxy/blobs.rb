# frozen_string_literal: true

FactoryBot.modify do
  factory :dependency_proxy_blob do
    trait :verification_succeeded do
      with_file
      verification_checksum { 'abc' }
      verification_state { ::DependencyProxy::Blob.verification_state_value(:verification_succeeded) }
    end

    trait :verification_failed do
      with_file
      verification_failure { 'Could not calculate the checksum' }
      verification_state { ::DependencyProxy::Blob.verification_state_value(:verification_failed) }

      # Set the current Geo node to primary to avoid a foreign key violation when saving verification details.
      # The create callback resets verification to pending, so restore the trait state after creation.
      after(:create) do |instance, evaluator|
        instance.verification_failure = evaluator.verification_failure
        instance.verification_failed!
      end
    end
  end
end
