# frozen_string_literal: true

# Ignore dynamically managed partitions in static application schema, and the pg_ash schema,
# which gitlab:db:pg_ash:install creates outside migrations
ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags = [
  "-T", "#{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.*",
  "-N", Gitlab::Database::PgAsh::SCHEMA_NAME
]
