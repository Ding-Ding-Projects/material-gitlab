# frozen_string_literal: true

class AddFoundationalFlowOptOutsCatalogItemFk < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_concurrent_foreign_key :foundational_flow_opt_outs, :ai_catalog_items, column: :catalog_item_id, # rubocop:disable Migration/ForeignKeysToDestroyServiceTables, Lint/RedundantCopDisableDirective -- cascade-only, listed in destroy_service_foreign_keys_todo.yml, redundant in FOSS
      on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :foundational_flow_opt_outs, column: :catalog_item_id
    end
  end
end
