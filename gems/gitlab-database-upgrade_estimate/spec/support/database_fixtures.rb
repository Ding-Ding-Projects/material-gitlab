# frozen_string_literal: true

# Tables, schemas, roles, a database and a tablespace for the collector spec. Every name starts with
# ue_spec, which is how cleanup_fixtures finds what an example that failed half way left behind.
module DatabaseFixtures
  EXTRA_SCHEMA = "ue_spec_extra"
  OWNER_ROLE = "ue_spec_owner"
  READER_ROLE = "ue_spec_reader"
  TABLESPACE = "ue_spec_ts"
  ICU_DATABASE = "ue_spec_icu"
  COLUMNS_SQL = <<~SQL.chomp
    id bigint NOT NULL, val integer, note text, tag text COLLATE "C", flag boolean, blank integer
  SQL

  def exec_sql(sql)
    adapter.execute(sql)
  end

  def query(sql)
    adapter.select_all(sql)
  end

  def setup_fixtures
    cleanup_fixtures
    exec_sql("CREATE SCHEMA #{EXTRA_SCHEMA}")
    create_schema_migrations(adapter)
  end

  def teardown_fixtures
    cleanup_fixtures
    exec_sql("DROP TABLE IF EXISTS schema_migrations")
  end

  def create_schema_migrations(connection)
    connection.execute(<<~SQL)
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version character varying NOT NULL,
        finished_at timestamp with time zone DEFAULT now()
      )
    SQL
  end

  def cleanup_fixtures
    exec_sql("RESET ALL")
    exec_sql("DROP DATABASE IF EXISTS #{ICU_DATABASE}")
    exec_sql("DROP SCHEMA IF EXISTS #{EXTRA_SCHEMA} CASCADE")

    query(<<~SQL).each { |row| exec_sql("DROP TABLE IF EXISTS public.#{row['name']} CASCADE") }
      SELECT c.relname AS name
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND starts_with(c.relname, 'ue_spec_')
        AND c.relkind IN ('r', 'p') AND NOT c.relispartition
    SQL

    exec_sql("DROP TABLESPACE IF EXISTS #{TABLESPACE}")
    [OWNER_ROLE, READER_ROLE].each { |role| drop_role(role) }
  end

  def drop_role(role)
    return if query("SELECT 1 FROM pg_roles WHERE rolname = '#{role}'").empty?

    exec_sql("DROP OWNED BY #{role}")
    exec_sql("DROP ROLE #{role}")
  end

  def create_table(name, schema: "public", tablespace: nil)
    exec_sql(<<~SQL)
      CREATE TABLE #{schema}.#{name} (#{COLUMNS_SQL}) WITH (autovacuum_enabled = false) #{in_tablespace(tablespace)}
    SQL
  end

  def create_partitioned(name, tablespace: nil)
    exec_sql("CREATE TABLE public.#{name} (#{COLUMNS_SQL}) PARTITION BY RANGE (id) #{in_tablespace(tablespace)}")
  end

  def create_partition(name, parent, bounds, schema: "public", tablespace: nil, partitioned: false)
    storage = partitioned ? "PARTITION BY RANGE (id)" : "WITH (autovacuum_enabled = false)"

    exec_sql(<<~SQL)
      CREATE TABLE #{schema}.#{name} PARTITION OF #{parent}
        FOR VALUES FROM (#{bounds.begin}) TO (#{bounds.end}) #{storage} #{in_tablespace(tablespace)}
    SQL
  end

  # val is an SQL expression over the id i. The blank column stays NULL.
  def insert_rows(table, ids, val: "i % 10")
    exec_sql(<<~SQL)
      INSERT INTO #{table} (id, val, note, tag, flag)
      SELECT i, #{val}, 'note ' || i, 'tag', i % 2 = 0 FROM generate_series(#{ids.begin}, #{ids.end}) i
    SQL
  end

  def create_in_place_tablespace
    exec_sql("SET allow_in_place_tablespaces = on")
    exec_sql("CREATE TABLESPACE #{TABLESPACE} LOCATION ''")
  end

  def create_roles
    [OWNER_ROLE, READER_ROLE].each { |role| exec_sql("CREATE ROLE #{role}") }
    exec_sql("GRANT SELECT ON schema_migrations TO #{READER_ROLE}")
  end

  def as_role(role)
    exec_sql("SET ROLE #{role}")
    yield
  ensure
    exec_sql("RESET ROLE")
  end

  def relation_size(table)
    query("SELECT pg_relation_size('#{table}'::regclass) AS size").first["size"]
  end

  def relation_pages(table)
    query("SELECT relpages FROM pg_class WHERE oid = '#{table}'::regclass").first["relpages"]
  end

  def relation_tuples(table)
    query("SELECT reltuples FROM pg_class WHERE oid = '#{table}'::regclass").first["reltuples"]
  end

  def database_tablespace
    query(<<~SQL).first["spcname"]
      SELECT t.spcname
      FROM pg_database d JOIN pg_tablespace t ON t.oid = d.dattablespace
      WHERE d.datname = current_database()
    SQL
  end

  def stats_of(table, column, inherited:)
    schema, name = table.include?(".") ? table.split(".") : ["public", table]

    query(<<~SQL).first
      SELECT avg_width, null_frac, n_distinct, correlation
      FROM pg_stats
      WHERE schemaname = '#{schema}' AND tablename = '#{name}' AND attname = '#{column}' AND inherited = #{inherited}
    SQL
  end

  private

  def in_tablespace(tablespace)
    tablespace ? "TABLESPACE #{tablespace}" : ""
  end
end
