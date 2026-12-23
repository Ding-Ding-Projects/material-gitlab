# frozen_string_literal: true

class AddWorkItemAgentPlansCurrentVersionForeignKey < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  SOURCE = :work_item_agent_plans
  TARGET = :work_item_agent_plan_versions
  COLUMNS = [:work_item_id, :current_version_id].freeze

  def up
    fk_name = foreign_key_name

    # add_concurrent_foreign_key cannot write SET NULL (column), which keeps the work_item_id of the plan.
    unless foreign_key_exists?(SOURCE, TARGET, name: fk_name)
      with_lock_retries do
        execute("LOCK TABLE #{TARGET}, #{SOURCE} IN SHARE ROW EXCLUSIVE MODE")
        execute(<<~SQL.squish)
          ALTER TABLE #{SOURCE}
          ADD CONSTRAINT #{fk_name}
          FOREIGN KEY (work_item_id, current_version_id)
          REFERENCES #{TARGET} (work_item_id, id)
          ON DELETE SET NULL (current_version_id)
          NOT VALID
        SQL
      end
    end

    validate_foreign_key SOURCE, COLUMNS, name: fk_name
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists SOURCE, name: foreign_key_name
    end
  end

  private

  def foreign_key_name
    concurrent_foreign_key_name(SOURCE, COLUMNS)
  end
end
