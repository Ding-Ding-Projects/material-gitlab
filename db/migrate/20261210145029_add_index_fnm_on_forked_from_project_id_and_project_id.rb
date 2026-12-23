# frozen_string_literal: true

class AddIndexFnmOnForkedFromProjectIdAndProjectId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = 'index_fnm_on_forked_from_project_id_and_project_id'

  def up
    add_concurrent_index :fork_network_members, %i[forked_from_project_id project_id], name: INDEX_NAME
  end

  # @note Reversibility tested on the development main database: down drops the index, up recreates it.
  def down
    remove_concurrent_index_by_name :fork_network_members, INDEX_NAME
  end
end
