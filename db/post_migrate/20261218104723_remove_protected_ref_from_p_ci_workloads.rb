# frozen_string_literal: true

class RemoveProtectedRefFromPCiWorkloads < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def up
    remove_column :p_ci_workloads, :protected_ref, if_exists: true
  end

  # @note Reversibility tested locally by running up, down, up on the main and ci databases.
  def down
    add_column :p_ci_workloads, :protected_ref, :boolean, default: false, null: false, if_not_exists: true
  end
end
