# frozen_string_literal: true

class DropTargetedMessagesTables < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    drop_table :targeted_message_dismissals, if_exists: true
    drop_table :targeted_message_namespaces, if_exists: true
    drop_table :targeted_messages, if_exists: true
  end

  # @note Reversibility tested with db:migrate:down and db:migrate for all four versions on a local GDK database.
  def down
    create_table :targeted_messages, if_not_exists: true do |t|
      t.timestamps_with_timezone null: false
      t.integer :target_type, limit: 2, default: 0, null: false
      t.datetime_with_timezone :starts_at, null: false
      t.datetime_with_timezone :ends_at, null: false
      t.integer :roles, limit: 2, array: true, default: [], null: false

      t.check_constraint 'starts_at < ends_at', name: 'check_targeted_messages_starts_at_before_ends_at'
    end

    create_table :targeted_message_namespaces, if_not_exists: true do |t|
      t.bigint :targeted_message_id, null: false
      t.bigint :namespace_id, null: false
      t.timestamps_with_timezone null: false
    end

    add_concurrent_index :targeted_message_namespaces, [:targeted_message_id, :namespace_id],
      unique: true, name: :index_targeted_message_namespaces_on_message_and_namespace
    add_concurrent_index :targeted_message_namespaces, :namespace_id,
      name: :index_targeted_message_namespaces_on_namespace_id

    add_concurrent_foreign_key :targeted_message_namespaces, :targeted_messages,
      column: :targeted_message_id, on_delete: :cascade, name: :fk_rails_5d78dba870

    create_table :targeted_message_dismissals, if_not_exists: true do |t|
      t.bigint :targeted_message_id, null: false
      t.bigint :user_id, null: false
      t.bigint :namespace_id, null: false
      t.timestamps_with_timezone null: false
    end

    add_concurrent_index :targeted_message_dismissals, :namespace_id,
      name: :index_targeted_message_dismissals_on_namespace_id
    add_concurrent_index :targeted_message_dismissals, :targeted_message_id,
      name: :index_targeted_message_dismissals_on_targeted_message_id
    add_concurrent_index :targeted_message_dismissals, [:user_id, :namespace_id, :targeted_message_id],
      unique: true, name: :index_targeted_message_dismissals_on_user_ns_targeted_message

    add_concurrent_foreign_key :targeted_message_dismissals, :targeted_messages,
      column: :targeted_message_id, on_delete: :cascade, name: :fk_rails_fa9d2df3f9
  end
end
