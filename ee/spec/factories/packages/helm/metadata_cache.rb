# frozen_string_literal: true

FactoryBot.modify do
  factory :helm_metadata_cache do
    with_file

    # The Geo create callback resets verification to pending, overwriting build-time state.
    # Persist verification directly on the state record after creation so the traits survive.
    trait(:verification_succeeded) do
      after(:create) do |instance|
        state = instance.packages_helm_metadata_cache_state
        state.verification_checksum = 'abc'
        state.verification_state = Packages::Helm::MetadataCache.verification_state_value(:verification_succeeded)
        state.save!
      end
    end

    trait(:verification_failed) do
      after(:create) do |instance|
        state = instance.packages_helm_metadata_cache_state
        state.verification_failure = 'Could not calculate the checksum'
        state.verification_state = Packages::Helm::MetadataCache.verification_state_value(:verification_failed)
        state.save!
      end
    end
  end
end
