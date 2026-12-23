# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The progress of a rotation for one table: its status in {RotationState}, and the operations of the pass
      # the planner runs next, read from the table's database.
      class RotationProgress
        include Gitlab::Utils::StrongMemoize

        STATUSES = %i[done exhausted].freeze

        # The job metrics' affected rows, by outcome. See {Gitlab::BackgroundOperation::ReencryptEncryptedColumns}.
        METRIC_KEYS = { reencrypted: 'update_all', skipped: 'skipped', conflict: 'conflict', error: 'error' }.freeze

        attr_reader :table

        def initialize(table, state:)
          @table = table
          @state = state
        end

        # @note `:done` or `:exhausted` once the planner stopped verifying the table, `:stopped` when an operation
        #   of the pass stopped, `:not_enqueued`, or the status of the pass's latest operation
        def status
          return final_status if pass_number.nil?
          return :stopped if operations.any?(&:stopped?)
          return :not_enqueued if operations.empty?

          operations.first.status_name
        end

        # @note The pass the planner runs or enqueues next: 0 re-encrypts the table and the others verify it, or
        #   nil once the table is done or exhausted
        def pass_number
          return if STATUSES.include?(recorded_status)
          return 0 if recorded_status.nil?

          return if planner.exhausted?(recorded_status)
          return if planner.only_rejected_rows?(state, table.name, recorded_status)

          recorded_status + 1
        end
        strong_memoize_attr :pass_number

        # @note As the planner, which enqueues a pass again when every earlier operation of the pass failed. Not
        #   as the planner's run for all tables: it holds the verification passes (1 and up) until every table's
        #   first pass is done, which this doesn't know, since it sees one table.
        def enqueueable?
          !pass_number.nil? && operations.all?(&:failed?)
        end

        # @note The highest cursor the jobs of the pass reached
        def cursor
          with_table_connection do
            operations.filter_map { |operation| operation.last_job&.max_cursor }.max
          end
        end
        strong_memoize_attr :cursor

        # @note The rows of the pass's succeeded jobs, by outcome. Only the pass's operations still attached: their
        #   partitions are detached once they end
        def counts
          return TableReencryptor::Counts.zero if operations.empty?

          values = with_table_connection do
            Gitlab::Database::BackgroundOperation::JobCellLocal.succeeded
              .where(worker_id: operations.map(&:id), worker_partition: operations.map(&:partition).uniq) # rubocop:disable CodeReuse/ActiveRecord -- reads the operations of another class
              .pick(*METRIC_KEYS.values.map { |key| metric_sum(key) })
          end

          # The job metrics count the rejected rows as errors and don't tell them apart, so `rejected` is always 0:
          # callers shouldn't show it
          TableReencryptor::Counts.new(*values.map(&:to_i), 0)
        end
        strong_memoize_attr :counts

        private

        attr_reader :state

        # @see RotationState#table_status
        def recorded_status
          state.table_status(table.name)
        end
        strong_memoize_attr :recorded_status

        # @note The planner records `:exhausted` on its next run once the last verification passes found rows, or
        #   when the last one only found rejected rows
        def final_status
          STATUSES.include?(recorded_status) ? recorded_status : :exhausted
        end

        # @note A pass has a few operations: one per failed run, and the last one
        def operations
          return [] if pass_number.nil?

          with_table_connection do
            Gitlab::Database::BackgroundOperation::WorkerCellLocal
              .with_config(job_class_name, table.name, table.key_columns.first, job_arguments)
              .ordered_by_created_at_desc
              .to_a
          end
        end
        strong_memoize_attr :operations

        def key_family
          KeyFamily.find!(state.key_family)
        end

        def job_arguments
          planner.job_arguments(state.rotation_id, pass_number, key_family)
        end

        def metric_sum(key)
          Arel.sql(
            "COALESCE(SUM((SELECT SUM(value::bigint) " \
              "FROM jsonb_array_elements_text(metrics -> 'affected_rows' -> #{connection.quote(key)}) AS value)), 0)"
          )
        end

        def with_table_connection(&block)
          Gitlab::Database::SharedModel.using_connection(connection, &block)
        end

        def connection
          Gitlab::Database::BackgroundOperation::WorkerCellLocal.table_connection_info(table.name).last
        end
        strong_memoize_attr :connection

        def job_class_name
          reencrypt_class.job_class_name(table)
        end

        def reencrypt_class
          Gitlab::BackgroundOperation::ReencryptEncryptedColumns
        end

        def planner
          ::Database::DbKeyBaseReencryptionPlannerWorker
        end
      end
    end
  end
end
