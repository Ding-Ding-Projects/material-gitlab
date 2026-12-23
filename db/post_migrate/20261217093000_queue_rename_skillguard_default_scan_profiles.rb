# frozen_string_literal: true

class QueueRenameSkillguardDefaultScanProfiles < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  restrict_gitlab_migration gitlab_schema: :gitlab_sec

  MIGRATION = 'RenameSkillguardDefaultScanProfiles'
  BATCH_SIZE = 1_000
  SUB_BATCH_SIZE = 100

  def up
    queue_batched_background_migration(
      MIGRATION,
      :security_scan_profiles,
      :id,
      batch_size: BATCH_SIZE,
      sub_batch_size: SUB_BATCH_SIZE,
      job_interval: 2.minutes
    )
  end

  def down
    delete_batched_background_migration(MIGRATION, :security_scan_profiles, :id, [])
  end
end
