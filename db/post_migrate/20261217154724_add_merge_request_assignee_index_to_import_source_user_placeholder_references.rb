# frozen_string_literal: true

class AddMergeRequestAssigneeIndexToImportSourceUserPlaceholderReferences < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  TABLE_NAME = :import_source_user_placeholder_references
  INDEX_NAME = 'idx_import_placeholder_refs_on_mr_assignee_numeric_key'

  def up
    add_concurrent_index TABLE_NAME, :numeric_key, where: "model = 'MergeRequestAssignee'", name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name TABLE_NAME, INDEX_NAME
  end
end
