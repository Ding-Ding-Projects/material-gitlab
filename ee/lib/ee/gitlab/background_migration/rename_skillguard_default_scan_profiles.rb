# frozen_string_literal: true

module EE
  module Gitlab
    module BackgroundMigration
      module RenameSkillguardDefaultScanProfiles
        extend ActiveSupport::Concern
        extend ::Gitlab::Utils::Override

        SKILLGUARD_SCAN_TYPE = 6
        OLD_NAME = 'SkillGuard (default)'
        NEW_NAME = 'Skill Analyzer (default)'
        CHILD_ROWS_DELETE_BATCH_SIZE = 100

        # A non-deleted profile of the same namespace already holds the new name (case-insensitive),
        # so renaming would violate index_security_scan_profiles_unique_name_not_deleted.
        COLLISION_SQL = <<~SQL.squish
          EXISTS (
            SELECT 1 FROM security_scan_profiles existing
            WHERE existing.namespace_id = security_scan_profiles.namespace_id
              AND existing.scan_type = security_scan_profiles.scan_type
              AND existing.deleted_at IS NULL
              AND lower(existing.name) = lower(:new_name)
          )
        SQL

        class ScanProfilesProject < ::SecApplicationRecord
          self.table_name = 'security_scan_profiles_projects'
        end

        class ScanProfileProjectStatus < ::SecApplicationRecord
          self.table_name = 'security_scan_profile_project_statuses'
        end

        prepended do
          cursor :id
          operation_name :rename_skillguard_default_scan_profiles
          feature_category :security_asset_inventories
        end

        override :perform
        def perform
          each_sub_batch do |sub_batch|
            targets = sub_batch.where(
              scan_type: SKILLGUARD_SCAN_TYPE, name: OLD_NAME, gitlab_recommended: true, deleted_at: nil
            )

            targets.where(COLLISION_SQL, new_name: NEW_NAME).pluck(:id).each { |id| delete_duplicated(sub_batch, id) }
            targets.where.not(COLLISION_SQL, new_name: NEW_NAME).update_all(name: NEW_NAME, updated_at: Time.current)
          end
        end

        private

        def delete_duplicated(sub_batch, id)
          [ScanProfilesProject, ScanProfileProjectStatus].each do |model|
            loop do
              ids = model.where(security_scan_profile_id: id).limit(CHILD_ROWS_DELETE_BATCH_SIZE).pluck(:id)
              break if ids.empty?

              model.where(id: ids).delete_all
            end
          end

          sub_batch.where(id: id).delete_all
        end
      end
    end
  end
end
