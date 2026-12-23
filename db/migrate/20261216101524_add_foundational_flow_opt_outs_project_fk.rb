# frozen_string_literal: true

class AddFoundationalFlowOptOutsProjectFk < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_concurrent_foreign_key :foundational_flow_opt_outs, :projects, column: :project_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :foundational_flow_opt_outs, column: :project_id
    end
  end
end
