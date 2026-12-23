# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      # The ops feature flags that stop partition management, globally or for one database.
      # rubocop:disable Gitlab/FeatureFlagWithoutActor -- instance-wide ops kill switches, there is no actor
      module FeatureFlags
        extend self

        def blocking_feature_flag(database_name = nil)
          if Feature.enabled?(:disallow_database_ddl_feature_flags, type: :ops)
            :disallow_database_ddl_feature_flags
          elsif Feature.disabled?(:partition_manager_sync_partitions, type: :ops)
            :partition_manager_sync_partitions
          else
            database_blocking_feature_flag(database_name)
          end
        end

        def unless_ff_gated(database_name, message)
          blocking_flag = database_blocking_feature_flag(database_name)

          if blocking_flag
            Gitlab::AppLogger.warn(message: message, feature_flag: blocking_flag, database_name: database_name)
            return blocking_flag
          end

          yield

          nil
        end

        private

        def database_blocking_feature_flag(database_name)
          return unless database_name

          disabled =
            case database_name.to_s
            when 'main' then Feature.disabled?(:partition_manager_sync_partitions_main, type: :ops)
            when 'ci' then Feature.disabled?(:partition_manager_sync_partitions_ci, type: :ops)
            when 'sec' then Feature.disabled?(:partition_manager_sync_partitions_sec, type: :ops)
            when 'pm' then Feature.disabled?(:partition_manager_sync_partitions_pm, type: :ops)
            end

          :"partition_manager_sync_partitions_#{database_name}" if disabled
        end
      end
      # rubocop:enable Gitlab/FeatureFlagWithoutActor
    end
  end
end
