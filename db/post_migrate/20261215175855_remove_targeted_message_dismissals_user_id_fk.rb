# frozen_string_literal: true

class RemoveTargetedMessageDismissalsUserIdFk < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  SOURCE_TABLE = :targeted_message_dismissals
  TARGET_TABLE = :users
  COLUMN = :user_id
  FK_NAME = :fk_c3ccbe51e2

  # With reverse lock order, `up` and `down` both run `LOCK TABLE users, targeted_message_dismissals`. That spans
  # gitlab_main_user and gitlab_main_cell_setting, which the spec-only cross-join analyzer rejects. In production,
  # the wrapper only yields.
  CROSS_JOIN_URL = 'https://gitlab.com/gitlab-org/gitlab/-/issues/637389'

  def up
    ::Gitlab::Database.allow_cross_joins_across_databases(url: CROSS_JOIN_URL) do
      with_lock_retries do
        remove_foreign_key_if_exists SOURCE_TABLE, TARGET_TABLE,
          column: COLUMN, name: FK_NAME, reverse_lock_order: true
      end
    end
  end

  # @note Reversibility tested with db:migrate:down and db:migrate for all four versions on a local GDK database.
  def down
    ::Gitlab::Database.allow_cross_joins_across_databases(url: CROSS_JOIN_URL) do
      add_concurrent_foreign_key SOURCE_TABLE, TARGET_TABLE,
        column: COLUMN, on_delete: :cascade, name: FK_NAME
    end
  end
end
