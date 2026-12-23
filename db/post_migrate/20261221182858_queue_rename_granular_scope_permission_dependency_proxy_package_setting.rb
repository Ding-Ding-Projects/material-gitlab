# frozen_string_literal: true

class QueueRenameGranularScopePermissionDependencyProxyPackageSetting < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  MIGRATION = 'RenameGranularScopePermissionDependencyProxyPackageSetting'

  def up
    queue_batched_background_migration(
      MIGRATION,
      :granular_scopes,
      :id
    )
  end

  def down
    delete_batched_background_migration(MIGRATION, :granular_scopes, :id, [])
  end
end
