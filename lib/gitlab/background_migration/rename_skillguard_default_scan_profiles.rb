# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    class RenameSkillguardDefaultScanProfiles < BatchedMigrationJob
      feature_category :security_asset_inventories

      def perform; end
    end
  end
end

Gitlab::BackgroundMigration::RenameSkillguardDefaultScanProfiles.prepend_mod
