# frozen_string_literal: true

module Cells
  # The current key rotation of each key family, for instance admins: when it was first seen, whether it's complete,
  # and how far each table is. Shared by the admin API and the Admin area page, so that they can't disagree.
  #
  # It reads only {Gitlab::Encryption::DbKeyBaseRotation::RotationState}, which stays correct after the background
  # operations are detached, and never scans the encrypted tables.
  class EncryptionKeyRotationsPresenter
    # `no_rotation` has one key, so nothing to rotate. `not_started` has more keys, but the rotation wasn't seen yet.
    KEY_FAMILY_STATUSES = %w[no_rotation not_started in_progress completed].freeze

    # The statuses of the planner: `first_pass` and `verification` are the pass a table is on, the others are final.
    # See {Database::DbKeyBaseReencryptionPlannerWorker}.
    TABLE_STATUSES = %w[first_pass verification done exhausted].freeze

    KeyFamily = Data.define(:key_family, :status, :rotation_id, :first_seen_at, :completed_at, :tables) do
      def completed?
        status == 'completed'
      end
      alias_method :completed, :completed?

      def tables_count
        tables.size
      end

      def done_tables_count
        tables.count { |table| table.status == 'done' }
      end

      def exhausted_tables_count
        tables.count { |table| table.status == 'exhausted' }
      end
    end

    # `pass` is the pass the table is on, 0 for the first one, or nil once it's `done` or `exhausted`. A table can wait
    # for a free slot, or for the first pass of every other table, before its pass is enqueued.
    Table = Data.define(:table_name, :status, :pass)

    def key_families
      [db_key_base]
    end

    private

    def db_key_base
      key_family = Gitlab::Encryption::DbKeyBaseRotation::RotationTables::DEFAULT_KEY_FAMILY
      if Gitlab::Encryption::KeyProvider[:db_key_base].decryption_keys.one?
        return KeyFamily.new(key_family: key_family, status: 'no_rotation', rotation_id: nil, first_seen_at: nil,
          completed_at: nil, tables: [])
      end

      state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
        Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id, key_family: key_family
      )
      snapshot = state.snapshot
      table_names = Gitlab::Encryption::DbKeyBaseRotation::RotationTables.in_order.map(&:name)

      KeyFamily.new(
        key_family: key_family,
        status: rotation_status(snapshot.first_seen_at, snapshot.completed_at),
        rotation_id: state.rotation_id,
        first_seen_at: snapshot.first_seen_at,
        completed_at: snapshot.completed_at,
        tables: table_names.map { |name| table(name, snapshot.table_statuses[name]) }
      )
    end

    def rotation_status(first_seen_at, completed_at)
      return 'completed' if completed_at
      return 'in_progress' if first_seen_at

      'not_started'
    end

    def table(name, status)
      case status
      when Symbol then Table.new(table_name: name, status: status.to_s, pass: nil)
      when Integer then Table.new(table_name: name, status: 'verification', pass: status + 1)
      else Table.new(table_name: name, status: 'first_pass', pass: 0)
      end
    end
  end
end
