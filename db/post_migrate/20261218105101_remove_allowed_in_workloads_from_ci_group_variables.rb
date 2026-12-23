# frozen_string_literal: true

class RemoveAllowedInWorkloadsFromCiGroupVariables < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def up
    remove_column :ci_group_variables, :allowed_in_workloads, if_exists: true
  end

  def down
    add_column :ci_group_variables, :allowed_in_workloads, :boolean, default: false, null: false, if_not_exists: true
  end
end
