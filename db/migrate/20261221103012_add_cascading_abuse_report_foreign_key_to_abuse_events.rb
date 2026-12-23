# frozen_string_literal: true

class AddCascadingAbuseReportForeignKeyToAbuseEvents < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :abuse_events, :abuse_reports, column: :abuse_report_id, on_delete: :cascade
  end

  # @note Reversibility tested: down, up, down, up leaves db/structure.sql unchanged.
  def down
    with_lock_retries do
      remove_foreign_key_if_exists :abuse_events, column: :abuse_report_id, on_delete: :cascade
    end
  end
end
