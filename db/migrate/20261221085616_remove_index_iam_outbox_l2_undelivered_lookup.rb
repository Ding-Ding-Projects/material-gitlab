# frozen_string_literal: true

class RemoveIndexIamOutboxL2UndeliveredLookup < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = 'index_iam_outbox_l2_undelivered_lookup'

  def up
    remove_concurrent_index_by_name :iam_outbox, INDEX_NAME
  end

  def down
    add_concurrent_index :iam_outbox, [:entity_type, :entity_id, :event_type],
      where: 'l2_delivered_at IS NULL', name: INDEX_NAME
  end
end
