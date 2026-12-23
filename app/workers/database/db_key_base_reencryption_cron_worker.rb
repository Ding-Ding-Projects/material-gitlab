# frozen_string_literal: true

module Database # rubocop:disable Gitlab/BoundedContexts -- home of the other database maintenance workers
  # Starts the re-encryption of each key family with {DbKeyBaseReencryptionPlannerWorker} once the family's current
  # key has been seen for {START_DELAY}. The delay covers the first runbook step, when the old key still encrypts,
  # and the rollout of a new key, while some nodes still use the old config.
  #
  # Each family's start delay and completion are its own. A family that doesn't
  # {Gitlab::Encryption::DbKeyBaseRotation::KeyFamily#auto_start?} is only re-encrypted when the planner is run by hand.
  class DbKeyBaseReencryptionCronWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- the operations it starts pause on database health signals
    include ApplicationWorker
    include CronjobQueue # rubocop:disable Scalability/CronWorkerContext -- not scoped to a project or namespace

    data_consistency :sticky
    feature_category :cell
    urgency :low
    deduplicate :until_executed
    idempotent!

    START_DELAY = 24.hours

    def perform
      return if Gitlab::Database.read_only?

      Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.families.each do |key_family|
        start(key_family) if key_family.auto_start? && key_family.rotating?
      end
    end

    private

    def start(key_family)
      state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
        key_family.current_rotation_id, key_family: key_family.name
      )
      return if state.completed?
      return if state.record_first_seen!.after?(START_DELAY.ago)

      # The planner reschedules itself with the same arguments, so that they deduplicate each other
      DbKeyBaseReencryptionPlannerWorker.perform_async(
        *DbKeyBaseReencryptionPlannerWorker.planner_arguments(nil, key_family.name)
      )
    end
  end
end
