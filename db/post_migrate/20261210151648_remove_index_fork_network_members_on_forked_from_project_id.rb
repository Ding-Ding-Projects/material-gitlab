# frozen_string_literal: true

class RemoveIndexForkNetworkMembersOnForkedFromProjectId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = 'index_fork_network_members_on_forked_from_project_id'

  # @note index_fnm_on_forked_from_project_id_and_project_id covers this index and fk_b01280dae4.
  def up
    remove_concurrent_index_by_name :fork_network_members, INDEX_NAME
  end

  # @note Reversibility tested on the development main database: down recreates the index, up drops it.
  def down
    add_concurrent_index :fork_network_members, :forked_from_project_id, name: INDEX_NAME
  end
end
