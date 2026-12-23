# frozen_string_literal: true

class FixMisnamedPCiJobArtifactsIndexes < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  TABLE_NAME = 'p_ci_job_artifacts'

  INDEXES_TO_RENAME = [
    { columns: %w[id], old_name: 'p_ci_job_artifacts_id_convert_to_bigint_idx', new_name: 'p_ci_job_artifacts_id_idx' },
    {
      columns: %w[project_id id],
      old_name: 'p_ci_job_artifacts_project_id_id_convert_to_bigint_idx',
      new_name: 'p_ci_job_artifacts_project_id_id_idx1'
    }
  ].freeze

  def up
    INDEXES_TO_RENAME.each do |index|
      columns, old_name, new_name = index.values_at(:columns, :old_name, :new_name)

      next if index_exists?(TABLE_NAME, columns, name: new_name)
      next unless index_exists?(TABLE_NAME, columns, name: old_name)

      with_lock_retries { rename_index(TABLE_NAME, old_name, new_name) }
    end
  end

  def down
    # no-op: the old names were never the intended state
  end
end
