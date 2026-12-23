# frozen_string_literal: true

class DropDeprecatedPathColumnsFromGroupSecretsManagers < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  TABLE_NAME = :group_secrets_managers

  def up
    with_lock_retries do
      remove_column TABLE_NAME, :root_namespace_path, if_exists: true
      remove_column TABLE_NAME, :group_path, if_exists: true
    end
  end

  def down
    with_lock_retries do
      add_column TABLE_NAME, :root_namespace_path, :text, if_not_exists: true
      add_column TABLE_NAME, :group_path, :text, if_not_exists: true
    end

    add_text_limit TABLE_NAME, :root_namespace_path, 64
    add_text_limit TABLE_NAME, :group_path, 64
  end
end
