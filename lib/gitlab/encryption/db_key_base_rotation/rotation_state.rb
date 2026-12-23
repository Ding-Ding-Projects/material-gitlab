# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The progress of a key rotation: when it was first seen, each table's verification passes, and whether it's
      # complete. Kept in {Cells::EncryptionKeyRotation} and {Cells::EncryptionKeyRotationTable}, since background
      # operations and their jobs are detached about 2 weeks after they finish.
      #
      # @note Reads use the primary: a job records its rows on the main database while its operation may be on
      #   another one, so a replica could still miss them when the operation is seen finished. Writes open no
      #   transaction, so call them outside any transaction of another database.
      # @note The first sighting, an exhausted table and the completion each record an instance audit event in EE,
      #   once: only the call that makes the transition records it, so a rerun or another node doesn't. A failed
      #   audit write is tracked, not retried, so it doesn't stop the rotation.
      class RotationState
        include Gitlab::Utils::StrongMemoize

        Snapshot = Data.define(:first_seen_at, :completed_at, :table_statuses)

        # @param rotation_id [String] {Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id}
        # @param key_family [Symbol] a key of {Cells::EncryptionKeyRotation.key_families}
        # @raise [ArgumentError] when the key family is unknown
        def initialize(rotation_id, key_family: :db_key_base)
          unless ::Cells::EncryptionKeyRotation.key_families.key?(key_family.to_s)
            raise ArgumentError, "Unknown key family: #{key_family}"
          end

          @rotation_id = rotation_id
          @key_family = key_family
        end

        attr_reader :rotation_id, :key_family

        # @return [ActiveSupport::TimeWithZone] when the rotation was first seen, which is now on the first call
        def record_first_seen!
          rotation.created_at
        end

        # @return [ActiveSupport::TimeWithZone, nil] when the rotation was first seen, or nil before it was
        def first_seen_at
          find_rotation&.created_at
        end

        # @return [Boolean]
        def completed?
          find_rotation&.completed_at.present?
        end

        # @note True only for the call that completed the rotation
        def complete!
          completed = rotation.complete!
          audit_event('encryption_key_rotation_completed', 'Encryption key rotation completed') if completed

          completed
        end

        def table_status(table_name)
          table = find_table(table_name)
          status_of(table) if table
        end

        # @note One read of the rotation, so that its times agree. A table without a row is missing from
        #   `table_statuses`. A status, there and from {#table_status}, is `:done` or `:exhausted`, else the
        #   number of the table's last finished pass, or nil before its first pass finished.
        def snapshot
          use_primary do
            found = find_rotation
            next Snapshot.new(first_seen_at: nil, completed_at: nil, table_statuses: {}) unless found

            table_statuses = found.tables.to_h { |table| [table.table_name, status_of(table)] }
            Snapshot.new(first_seen_at: found.created_at, completed_at: found.completed_at,
              table_statuses: table_statuses)
          end
        end

        # @raise [ArgumentError] when the status is unknown
        # @note True only for the call that recorded the table's final status
        def finish_table!(table_name, status)
          unless ::Cells::EncryptionKeyRotationTable.statuses.key?(status.to_s)
            raise ArgumentError, "Unknown status: #{status.inspect}"
          end

          finished = table(table_name).finish!(status)

          if finished && status.to_s == 'exhausted'
            audit_event('encryption_key_rotation_table_exhausted',
              "Encryption key rotation could not verify table #{table_name}; rows may remain on an older key",
              table_name: table_name)
          end

          finished
        end

        # @param table_name [String]
        # @param pass_number [Integer]
        # @return [void]
        # @raise [ArgumentError] when the pass number isn't an Integer
        # @note A pass found rows when it re-encrypted a row or left one behind, so it can't be the last
        def found_rows!(table_name, pass_number)
          raise ArgumentError, "Not a pass number: #{pass_number.inspect}" unless pass_number.is_a?(Integer)

          table(table_name).add_pass_with_rows!(pass_number)
        end

        def found_rows?(table_name, pass_number)
          passes_with_rows(table_name).include?(pass_number)
        end

        def passes_with_rows(table_name)
          find_table(table_name)&.passes_with_rows || []
        end

        # @raise [ArgumentError] when the pass number isn't an Integer
        # @note The rows may keep the old key's values, which another pass would fail to rotate the same way
        # @see TableReencryptor::Counts
        def rejected_rows!(table_name, pass_number)
          raise ArgumentError, "Not a pass number: #{pass_number.inspect}" unless pass_number.is_a?(Integer)

          table(table_name).add_pass_with_rejected_rows!(pass_number)
        end

        def rejected_rows?(table_name, pass_number)
          table = find_table(table_name)
          table.present? && table.passes_with_rejected_rows.include?(pass_number)
        end

        # @raise [ArgumentError] when the pass number isn't an Integer
        # @note Returns the table's status: `:done` when a verification pass found neither rows nor rejected rows,
        #   the status the table already had (`:done` or `:exhausted`), else its last finished pass. Keeps a later
        #   pass: the planner and the operation's callback can record in either order.
        def pass_finished!(table_name, pass_number)
          raise ArgumentError, "Not a pass number: #{pass_number.inspect}" unless pass_number.is_a?(Integer)

          table(table_name).finish_pass!(pass_number)
          table_status(table_name)
        end

        private

        def status_of(table)
          table.status&.to_sym || table.last_finished_pass
        end

        # @note Created when it's new
        def rotation
          ::Cells::EncryptionKeyRotation.find_or_create!(key_family: key_family, rotation_id: rotation_id) do |created|
            audit_event('encryption_key_rotation_started', 'Encryption key rotation started', created)
          end
        end
        strong_memoize_attr :rotation

        # @note A no-op that EE overrides to record an instance audit event. `target` is passed while
        #   {#rotation} is being memoized.
        def audit_event(name, message, target = rotation, **details); end

        # @param table_name [String]
        # @return [Cells::EncryptionKeyRotationTable] the table, which is created when it's new
        def table(table_name)
          ::Cells::EncryptionKeyRotationTable.find_or_create!(rotation: rotation, table_name: table_name)
        end

        # @return [Cells::EncryptionKeyRotation, nil] the rotation, read from the primary without creating it
        def find_rotation
          use_primary do
            ::Cells::EncryptionKeyRotation.find_rotation(key_family: key_family, rotation_id: rotation_id)
          end
        end

        # @param table_name [String]
        # @return [Cells::EncryptionKeyRotationTable, nil] the table, read from the primary without creating its
        #   rotation
        def find_table(table_name)
          use_primary do
            found = found_rotation
            ::Cells::EncryptionKeyRotationTable.find_table(rotation: found, table_name: table_name) if found
          end
        end

        # @return [Cells::EncryptionKeyRotation, nil] the rotation, read from the primary without creating it
        # @note Memoized once found, since its id doesn't change. A miss isn't, so a later read sees a new rotation.
        def found_rotation
          @found_rotation ||= find_rotation
        end

        def use_primary(&)
          load_balancer = ::Cells::EncryptionKeyRotation.load_balancer
          ::Gitlab::Database::LoadBalancing::SessionMap.current(load_balancer).use_primary(&)
        end
      end
    end
  end
end

Gitlab::Encryption::DbKeyBaseRotation::RotationState.prepend_mod
