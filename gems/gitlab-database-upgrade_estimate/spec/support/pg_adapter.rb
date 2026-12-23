# frozen_string_literal: true

require "etc"
require "pg"

# The collector adapter on a bare PG::Connection, typed the way ActiveRecord types results.
class PgAdapter
  DATABASE_PREFIX = "ue_spec"

  # The spec drops tables like schema_migrations, so it only runs against a database made for it.
  def initialize(dbname: ENV.fetch("PGDATABASE", "postgres"))
    unless dbname.start_with?(DATABASE_PREFIX)
      raise ArgumentError, "Refusing to run against database #{dbname.inspect}: " \
        "the spec drops tables, so its name must start with #{DATABASE_PREFIX}. Set PGDATABASE to such a database."
    end

    @conn = PG.connect(
      host: ENV.fetch("PGHOST", "localhost"),
      port: ENV.fetch("PGPORT", "5432"),
      user: ENV.fetch("PGUSER") { Etc.getlogin || ENV.fetch("USER", nil) },
      password: ENV.fetch("PGPASSWORD", nil),
      dbname: dbname,
      options: "-c client_min_messages=warning"
    )
    @conn.type_map_for_results = PG::BasicTypeMapForResults.new(@conn)
  end

  def select_all(sql)
    conn.exec(sql).to_a
  end

  def execute(sql)
    conn.exec(sql)

    nil
  end

  def read_only_transaction
    conn.exec("BEGIN")
    conn.exec("SET TRANSACTION READ ONLY")

    result = yield

    conn.exec("COMMIT")
    result
  rescue StandardError
    conn.exec("ROLLBACK")
    raise
  end

  def close
    conn.close
  end

  private

  attr_reader :conn
end
