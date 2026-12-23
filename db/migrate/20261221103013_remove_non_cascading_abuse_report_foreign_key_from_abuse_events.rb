# frozen_string_literal: true

class RemoveNonCascadingAbuseReportForeignKeyFromAbuseEvents < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  FOREIGN_KEY_NAME = 'fk_rails_55101e588c'

  def up
    with_lock_retries do
      remove_foreign_key_if_exists :abuse_events, :abuse_reports, name: FOREIGN_KEY_NAME, reverse_lock_order: true
    end
  end

  # @note Reversibility tested: down, up, down, up leaves db/structure.sql unchanged.
  def down
    add_concurrent_foreign_key :abuse_events, :abuse_reports, column: :abuse_report_id, name: FOREIGN_KEY_NAME,
      on_delete: nil
  end
end
