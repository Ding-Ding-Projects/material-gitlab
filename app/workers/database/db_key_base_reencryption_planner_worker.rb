# frozen_string_literal: true

module Database # rubocop:disable Gitlab/BoundedContexts -- home of the other database maintenance workers
  # Enqueues one {Gitlab::BackgroundOperation::ReencryptEncryptedColumns} operation per table with columns
  # encrypted with the keys of a key family, and, for `db_key_base`, one
  # {Gitlab::BackgroundOperation::ReencryptEncryptedFiles} operation per table with files encrypted with it.
  # {Gitlab::Encryption::DbKeyBaseRotation::RotationTables} picks the tables and their order, and skips some, such
  # as `p_ci_builds`.
  #
  # Each run plans one family, its second argument: see {Gitlab::Encryption::DbKeyBaseRotation::KeyFamily}.
  # A family's rotation, passes and completion are its own, but {MAX_UNFINISHED_OPERATIONS} counts the operations
  # of every family, so that rotating both at once doesn't double the load.
  #
  # The first pass has `[key_family, rotation_id]` as job arguments. Once every table's first pass is finished, each
  # table gets verification passes from its beginning, with `[key_family, rotation_id, 'verify', number]` as job
  # arguments. A table is done when a pass re-encrypts no rows and has no conflict, and the rotation is complete when
  # every table is done. Only rows that no older key decrypts, and missing files, are ignored: they fail the same way on
  # every pass, and there's nothing to rotate. Rows that fail otherwise are rejected, since they may still be on the old
  # key: for example, the database rejected their re-encrypted values, or an old GCM key decrypts them but they don't
  # deserialize. A pass that leaves only those makes the table exhausted, and keeps the rotation incomplete, without
  # more passes that would fail the same way. The progress is kept in
  # {Gitlab::Encryption::DbKeyBaseRotation::RotationState}, since finished operations are detached. Each operation
  # also records its pass there when it ends, so a pass that finished and was detached between two runs isn't
  # enqueued again. See {Gitlab::BackgroundOperation::ReencryptEncryptedColumns.operation_completed}.
  class DbKeyBaseReencryptionPlannerWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- the operations it enqueues pause on database health signals
    include ApplicationWorker
    include ExclusiveLeaseGuard

    data_consistency :sticky
    feature_category :cell
    urgency :low
    # Not `until_executed`: it holds the lock while `perform` runs, which would drop the planner's own reschedule.
    # The lease keeps runs from overlapping.
    deduplicate :until_executing, including_scheduled: true
    idempotent!

    # The scheduler runs up to `background_operations_max_jobs` (10 by default) per database
    MAX_UNFINISHED_OPERATIONS = 5
    RESCHEDULE_DELAY = 15.minutes
    LEASE_TIMEOUT = 10.minutes

    # A pass starts each table over, so a row that keeps failing doesn't make it run forever: a table is
    # exhausted once this many verification passes in a row found rows
    MAX_VERIFICATION_PASSES = 3
    VERIFICATION = 'verify'
    # The key family of a run without one, as scheduled before there was more than one
    DEFAULT_KEY_FAMILY = Gitlab::Encryption::DbKeyBaseRotation::RotationTables::DEFAULT_KEY_FAMILY

    # Pass 0 is the first pass, and the others verify it. `operations` are the pass's operations so far.
    Pass = Struct.new(:number, :operations)

    # @note A `db_key_base` job keeps the single argument that nodes still on the previous release accept. The cron
    #   only starts another family once a second key of it is configured, after the upgrade, and
    #   {DbKeyBaseReencryptionCronWorker::START_DELAY} later.
    def self.planner_arguments(table_names, key_family)
      key_family == DEFAULT_KEY_FAMILY ? [table_names] : [table_names, key_family]
    end

    # @param family [Gitlab::Encryption::DbKeyBaseRotation::KeyFamily]
    # @note Pass 0 is the first pass, the others verify the table
    def self.job_arguments(rotation_id, pass_number, family)
      pass_number == 0 ? [family.name, rotation_id] : [family.name, rotation_id, VERIFICATION, pass_number]
    end

    # @note Whether `last_finished_pass` was the last verification pass, so the table gets no more. Passes that
    #   find no rows or conflicts make the table done before, so reaching it means the last ones found rows.
    def self.exhausted?(last_finished_pass)
      last_finished_pass >= MAX_VERIFICATION_PASSES
    end

    # @note For a finished pass: a verification pass whose only finds were rejected rows exhausts the table
    def self.only_rejected_rows?(state, table_name, pass_number)
      pass_number > 0 && !state.found_rows?(table_name, pass_number) && state.rejected_rows?(table_name, pass_number)
    end

    # @param table_names [Array<String>, nil] the tables to re-encrypt, or nil for every table
    def perform(table_names = nil, key_family = DEFAULT_KEY_FAMILY)
      return if Gitlab::Database.read_only?

      @key_family = Gitlab::Encryption::DbKeyBaseRotation::KeyFamily.find!(key_family)
      return unless @key_family.rotating?

      # Runs with other tables or families aren't deduplicated, and would each count the operations before
      # enqueuing
      obtained = false
      try_obtain_lease do
        obtained = true
        plan(table_names)
      end

      reschedule(table_names) unless obtained
    end

    private

    attr_reader :key_family

    def plan(table_names)
      rotation_id = key_family.current_rotation_id
      state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(rotation_id, key_family: key_family.name)
      passes = Gitlab::Encryption::DbKeyBaseRotation::RotationTables
        .in_order(table_names, key_family: key_family.name)
        .index_with { |table| next_pass(table, state) }
      complete_rotation(state) if table_names.nil? && passes.each_value.all?(:done)

      # Verification passes catch the rows that nodes still on the old config updated below the cursor
      first_passes_done = passes.each_value.none? { |pass| pass.is_a?(Pass) && pass.number == 0 }
      passes.select! { |_table, pass| pass.is_a?(Pass) && (pass.number == 0 || first_passes_done) }

      reschedule(table_names) if enqueue_passes(rotation_id, passes)
    end

    def reschedule(table_names)
      self.class.perform_in(RESCHEDULE_DELAY, *self.class.planner_arguments(table_names, key_family.name))
    end

    # @note Returns whether a table waits for a free slot
    def enqueue_passes(rotation_id, passes)
      slots = Gitlab::Encryption::DbKeyBaseRotation::OperationSlots.new(key_family, rotation_id)
      waiting = false

      passes.each do |table, pass|
        next unless pass.operations.all?(&:failed?)

        if slots.take?(table)
          enqueue(table, job_arguments(rotation_id, pass.number))
        else
          waiting = true
        end
      end

      waiting
    end

    def lease_timeout
      LEASE_TIMEOUT
    end

    def lease_taken_log_level
      :info
    end

    # @note Returns the pass to run or that's running, or `:done` when a verification pass re-encrypted no rows
    #   and had no conflict, `:stopped` when an operation stopped, and `:exhausted` after
    #   {MAX_VERIFICATION_PASSES}, or after a verification pass whose only finds were rejected rows
    def next_pass(table, state)
      status = recorded_status(table, state)
      return status if status.is_a?(Symbol)

      ((status ? status + 1 : 0)..MAX_VERIFICATION_PASSES).each do |number|
        operations = operations_for(table, job_arguments(state.rotation_id, number))
        return :stopped if operations.any?(&:stopped?)

        # A failed operation of the pass left its range behind
        state.found_rows!(table.name, number) if number > 0 && operations.any?(&:failed?)
        return Pass.new(number, operations) if operations.none?(&:finished?)

        status = finish_pass(table, state, number)
        return status if status.is_a?(Symbol)
      end

      exhaust(table, state, exhausted_by: :max_verification_passes)
    end

    # @note The operation's callback records its pass, and leaves exhausting the table to the planner, which does
    #   it here for a table that ran out of verification passes or only has rejected rows
    def recorded_status(table, state)
      status = state.table_status(table.name)
      return status unless status.is_a?(Integer)
      return exhaust(table, state, exhausted_by: :rejected_rows) if only_rejected_rows?(state, table, status)
      return status unless self.class.exhausted?(status)

      exhaust(table, state, exhausted_by: :max_verification_passes)
    end

    def finish_pass(table, state, number)
      status = state.pass_finished!(table.name, number)
      return status if status.is_a?(Symbol)
      # Only rows that every pass would fail to rotate the same way are left
      return exhaust(table, state, exhausted_by: :rejected_rows) if only_rejected_rows?(state, table, status)

      status
    end

    def only_rejected_rows?(state, table, pass_number)
      self.class.only_rejected_rows?(state, table.name, pass_number)
    end

    def exhaust(table, state, exhausted_by:)
      log_exhausted(table, state.rotation_id, exhausted_by)
      state.finish_table!(table.name, :exhausted)
      :exhausted
    end

    def job_arguments(rotation_id, pass_number, family = key_family)
      self.class.job_arguments(rotation_id, pass_number, family)
    end

    def enqueue(table, arguments)
      worker_class.enqueue(
        job_class_name(table),
        table.name,
        table.key_columns.first,
        job_arguments: arguments,
        enqueued_by: self.class.name
      )
    end

    def complete_rotation(state)
      return unless state.complete!

      Gitlab::AppLogger.info(
        Labkit::Fields::CLASS_NAME => self.class.name,
        Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_completed',
        key_family: key_family.name,
        rotation_id: state.rotation_id
      )
    end

    def log_exhausted(table, rotation_id, exhausted_by)
      Gitlab::AppLogger.warn(
        Labkit::Fields::CLASS_NAME => self.class.name,
        Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_verification_exhausted',
        table_name: table.name,
        key_family: key_family.name,
        rotation_id: rotation_id,
        exhausted_by: exhausted_by
      )
    end

    # @note Operations are stored in the database of their table. There are few per rotation, one per
    #   failed run.
    def operations_for(table, arguments)
      Gitlab::Database::SharedModel.using_connection(connection_for(table)) do
        worker_class.with_config(job_class_name(table), table.name, table.key_columns.first, arguments).to_a
      end
    end

    def connection_for(table)
      worker_class.table_connection_info(table.name).last
    end

    def job_class_name(table)
      Gitlab::BackgroundOperation::ReencryptEncryptedColumns.job_class_name(table)
    end

    def worker_class
      Gitlab::Database::BackgroundOperation::WorkerCellLocal
    end
  end
end
