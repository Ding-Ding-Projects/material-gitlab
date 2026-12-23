# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The free slots of each database under the planner's `MAX_UNFINISHED_OPERATIONS`, which the planner takes
      # as it enqueues passes. See {::Database::DbKeyBaseReencryptionPlannerWorker}.
      class OperationSlots
        def initialize(key_family, rotation_id)
          @key_family = key_family
          @rotation_id = rotation_id
          @unfinished_counts = {}
        end

        # @note Takes the free slot of the table's database, if it has one
        def take?(table)
          connection = worker_class.table_connection_info(table.name).last
          database = Gitlab::Database.db_config_name(connection)
          unfinished_counts[database] ||= unfinished_count(connection)
          return false if unfinished_counts[database] >= planner::MAX_UNFINISHED_OPERATIONS

          unfinished_counts[database] += 1
          true
        end

        private

        attr_reader :key_family, :rotation_id, :unfinished_counts

        # @note Counts the operations of every table and pass of the current rotation of every family, not only the
        #   given ones, so that runs for other tables and families share the cap.
        def unfinished_count(connection)
          Gitlab::Database::SharedModel.using_connection(connection) do
            scope = worker_class.with_statuses(:queued, :active, :paused)
              .for_job_class(Gitlab::BackgroundOperation::ReencryptEncryptedColumns::ALL_JOB_CLASS_NAMES)

            current_rotation_ids.flat_map do |family, family_rotation_id|
              (0..planner::MAX_VERIFICATION_PASSES).map do |number|
                scope.with_job_arguments(planner.job_arguments(family_rotation_id, number, family))
              end
            end.reduce(:or).count
          end
        end

        # @note Each ID costs a key derivation, so they're derived once
        def current_rotation_ids
          @current_rotation_ids ||= KeyFamily.families.filter_map do |family|
            next [family, rotation_id] if family == key_family

            [family, family.current_rotation_id] if family.rotating?
          end.to_h
        end

        def worker_class
          Gitlab::Database::BackgroundOperation::WorkerCellLocal
        end

        def planner
          ::Database::DbKeyBaseReencryptionPlannerWorker
        end
      end
    end
  end
end
