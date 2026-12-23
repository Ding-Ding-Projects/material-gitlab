# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    class RenameGranularScopePermissionDependencyProxyPackageSetting < BatchedMigrationJob
      include Gitlab::Database::MigrationHelpers::GranularScopePermissions

      RENAMES = {
        'update_dependency_proxy_packages_setting' => 'update_dependency_proxy_package_setting'
      }.freeze

      feature_category :permissions
    end
  end
end
