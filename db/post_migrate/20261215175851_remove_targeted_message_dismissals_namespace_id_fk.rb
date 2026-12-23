# frozen_string_literal: true

class RemoveTargetedMessageDismissalsNamespaceIdFk < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  SOURCE_TABLE = :targeted_message_dismissals
  TARGET_TABLE = :namespaces
  COLUMN = :namespace_id
  FK_NAME = :fk_08c30af7ff

  def up
    with_lock_retries do
      remove_foreign_key_if_exists SOURCE_TABLE, TARGET_TABLE,
        column: COLUMN, name: FK_NAME, reverse_lock_order: true
    end
  end

  # @note Reversibility tested with db:migrate:down and db:migrate for all four versions on a local GDK database.
  def down
    add_concurrent_foreign_key SOURCE_TABLE, TARGET_TABLE,
      column: COLUMN, on_delete: :cascade, name: FK_NAME
  end
end
