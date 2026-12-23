# frozen_string_literal: true

require "time"
require_relative "snapshot"

module Gitlab
  module Database
    module UpgradeEstimate
      # Reads the snapshot of one database through an adapter whose select_all(sql) returns typed values, as
      # ActiveRecord does, and read_only_transaction { }. It runs seven queries, however many tables there are.
      class Collector
        # Top-level tables only: partitions are left out, and so are schemas outside the search path and
        # tables an earlier schema of the path hides, as it does from the unqualified names of migrations.
        TOP_LEVEL_TABLES_SQL = <<~SQL.chomp.freeze
          t.relkind IN ('r', 'p')
            AND NOT t.relispartition
            AND n.nspname = ANY (current_schemas(false))
            AND NOT EXISTS (
              SELECT 1
              FROM pg_class h
              JOIN pg_namespace hn ON hn.oid = h.relnamespace
              WHERE h.relname = t.relname
                AND array_position(current_schemas(false), hn.nspname) < array_position(current_schemas(false), n.nspname)
            )
        SQL

        DATABASE_TABLESPACE_JOINS_SQL = <<~SQL.chomp.freeze
          JOIN pg_database d ON d.datname = current_database()
          JOIN pg_tablespace dt ON dt.oid = d.dattablespace
        SQL

        SETTINGS_SQL = <<~SQL
          SELECT current_setting('server_version_num')::int AS server_version_num,
            pg_size_bytes(current_setting('maintenance_work_mem')) AS maintenance_work_mem_bytes,
            current_setting('max_parallel_maintenance_workers')::int AS max_parallel_maintenance_workers,
            current_setting('max_parallel_workers')::int AS max_parallel_workers,
            pg_size_bytes(current_setting('shared_buffers')) AS shared_buffers_bytes,
            pg_size_bytes(current_setting('effective_cache_size')) AS effective_cache_size_bytes,
            CASE WHEN d.datlocprovider = 'c' THEN d.datcollate ELSE d.datlocale END AS database_collation,
            d.datlocprovider AS database_locale_provider,
            dt.spcname AS database_tablespace,
            current_setting('data_checksums') = 'on' AS data_checksums,
            current_setting('wal_log_hints') = 'on' AS wal_log_hints,
            current_setting('default_tablespace') AS default_tablespace,
            current_setting('temp_tablespaces') AS temp_tablespaces
          FROM pg_database d
          JOIN pg_tablespace dt ON dt.oid = d.dattablespace
          WHERE d.datname = current_database()
        SQL

        # A partitioned table has no storage of its own: its size comes from the leaf partitions.
        TABLES_SQL = <<~SQL.freeze
          SELECT t.oid::bigint AS table_oid,
            t.relname AS name,
            COALESCE(ts.spcname, dt.spcname) AS tablespace,
            t.relkind = 'p' AS partitioned,
            has_table_privilege(t.oid, 'SELECT') AS readable,
            pg_relation_size(t.oid) AS heap_bytes,
            t.relpages,
            t.reltuples
          FROM pg_class t
          JOIN pg_namespace n ON n.oid = t.relnamespace
          LEFT JOIN pg_tablespace ts ON ts.oid = t.reltablespace
          #{DATABASE_TABLESPACE_JOINS_SQL}
          WHERE #{TOP_LEVEL_TABLES_SQL}
        SQL

        LEAF_PARTITIONS_SQL = <<~SQL.freeze
          SELECT t.oid::bigint AS table_oid,
            c.oid::bigint AS partition_oid,
            c.relname AS name,
            COALESCE(ts.spcname, dt.spcname) AS tablespace,
            pg_relation_size(c.oid) AS heap_bytes,
            c.relpages,
            c.reltuples
          FROM pg_class t
          JOIN pg_namespace n ON n.oid = t.relnamespace
          CROSS JOIN LATERAL pg_partition_tree(t.oid) pt
          JOIN pg_class c ON c.oid = pt.relid
          LEFT JOIN pg_tablespace ts ON ts.oid = c.reltablespace
          #{DATABASE_TABLESPACE_JOINS_SQL}
          WHERE t.relkind = 'p'
            AND pt.isleaf
            AND #{TOP_LEVEL_TABLES_SQL}
        SQL

        INDEXES_SQL = <<~SQL.freeze
          SELECT t.oid::bigint AS table_oid,
            ic.relname AS name,
            i.indisvalid AS valid
          FROM pg_class t
          JOIN pg_namespace n ON n.oid = t.relnamespace
          JOIN pg_index i ON i.indrelid = t.oid
          JOIN pg_class ic ON ic.oid = i.indexrelid
          WHERE #{TOP_LEVEL_TABLES_SQL}
        SQL

        COLUMNS_SQL = <<~SQL.freeze
          SELECT t.oid::bigint AS table_oid,
            a.attname AS name,
            ty.typname AS type,
            ty.typlen,
            ty.typalign,
            co.collname AS collation,
            co.collprovider AS collation_provider
          FROM pg_class t
          JOIN pg_namespace n ON n.oid = t.relnamespace
          JOIN pg_attribute a ON a.attrelid = t.oid
          JOIN pg_type ty ON ty.oid = a.atttypid
          LEFT JOIN pg_collation co ON co.oid = a.attcollation
          WHERE a.attnum > 0
            AND NOT a.attisdropped
            AND #{TOP_LEVEL_TABLES_SQL}
          ORDER BY t.oid, a.attnum
        SQL

        # Statistics only, no sampled values: most_common_vals, histogram_bounds and the like hold customer data.
        # OFFSET 0 keeps one indexed pg_stats lookup per relation; flattened, it is a nested loop over every pair.
        STATISTICS_SQL = <<~SQL.freeze
          WITH top_level AS (
            SELECT t.oid, t.relkind
            FROM pg_class t
            JOIN pg_namespace n ON n.oid = t.relnamespace
            WHERE #{TOP_LEVEL_TABLES_SQL}
          ), relations AS (
            SELECT oid FROM top_level
            UNION ALL
            SELECT pt.relid
            FROM top_level t
            CROSS JOIN LATERAL pg_partition_tree(t.oid) pt
            WHERE t.relkind = 'p' AND pt.isleaf
          )
          SELECT c.oid::bigint AS relation_oid,
            s.inherited,
            s.attname AS name,
            s.avg_width,
            s.null_frac,
            s.n_distinct,
            s.correlation
          FROM relations r
          JOIN pg_class c ON c.oid = r.oid
          JOIN pg_namespace n ON n.oid = c.relnamespace
          CROSS JOIN LATERAL (
            SELECT st.inherited, st.attname, st.avg_width, st.null_frac, st.n_distinct, st.correlation
            FROM pg_stats st
            WHERE st.schemaname = n.nspname AND st.tablename = c.relname
            OFFSET 0
          ) s
        SQL

        APPLIED_VERSIONS_SQL = "SELECT version FROM schema_migrations ORDER BY version"

        # The relation whose pg_stats rows describe the columns of a table.
        StatsSource = Struct.new(:name, :reltuples, :rows)

        # The rows of the queries that run once for all tables, grouped by table.
        TableRows = Struct.new(:leaves, :indexes, :columns, :statistics)

        # benchmark is accepted and ignored until the probe lands:
        # https://gitlab.com/gitlab-org/gitlab/-/work_items/645771
        def initialize(adapter:, database_name:, gitlab_version:, gitlab_schemas:, benchmark: true)
          @adapter = adapter
          @database_name = database_name
          @gitlab_version = gitlab_version
          @gitlab_schemas = gitlab_schemas
          @benchmark = benchmark
        end

        def collect
          adapter.read_only_transaction { snapshot }
        end

        private

        attr_reader :adapter, :database_name, :gitlab_version, :gitlab_schemas

        def snapshot
          settings = adapter.select_all(SETTINGS_SQL).first
          tables = adapter.select_all(TABLES_SQL)
          rows = TableRows.new(
            group_by_table(adapter.select_all(LEAF_PARTITIONS_SQL)),
            group_by_table(adapter.select_all(INDEXES_SQL)),
            group_by_table(adapter.select_all(COLUMNS_SQL)),
            adapter.select_all(STATISTICS_SQL).group_by { |row| row.values_at("relation_oid", "inherited") }
          )
          applied_versions = adapter.select_all(APPLIED_VERSIONS_SQL).map { |row| row["version"] }

          Snapshot.new(
            "schema_version" => Snapshot::SCHEMA_VERSION,
            "gitlab_version" => gitlab_version,
            "database_name" => database_name,
            "gitlab_schemas" => gitlab_schemas,
            "collected_at" => Time.now.utc.iso8601,
            "applied_versions" => applied_versions,
            "settings" => settings,
            "tables" => tables.map { |table| table_entry(table, rows) }.sort_by { |entry| entry["name"] },
            "benchmark" => nil
          )
        end

        def group_by_table(rows)
          rows.group_by { |row| row["table_oid"] }
        end

        def table_entry(table, rows)
          oid = table["table_oid"]
          leaves = rows.leaves.fetch(oid, [])
          columns = rows.columns.fetch(oid, [])
          indexes = rows.indexes.fetch(oid, [])
          partitions = leaves.map { |leaf| partition_entry(leaf) }.sort_by { |partition| partition["name"] }
          source = stats_source(table, leaves, rows.statistics)

          {
            "name" => table["name"],
            "tablespace" => table["tablespace"],
            **sizes(table, partitions),
            "analyzed" => source.reltuples >= 0 && source.rows.any?,
            "readable" => table["readable"],
            "partitioned" => table["partitioned"],
            "partitions" => partitions,
            "index_names" => index_names(indexes, valid: true),
            "invalid_index_names" => index_names(indexes, valid: false),
            "columns_source" => source.name,
            "columns" => columns_entry(columns, source.rows.to_h { |row| [row["name"], row] })
          }
        end

        def partition_entry(leaf)
          {
            "name" => leaf["name"],
            "tablespace" => leaf["tablespace"],
            "heap_bytes" => leaf["heap_bytes"],
            "reltuples" => leaf["reltuples"].round,
            "relpages" => leaf["relpages"]
          }
        end

        def sizes(table, partitions)
          return ordinary_sizes(table) unless table["partitioned"]

          analyzed_tuples = partitions.map { |partition| partition["reltuples"] }.select { |tuples| tuples >= 0 }

          {
            "heap_bytes" => partitions.sum { |partition| partition["heap_bytes"] },
            "reltuples" => analyzed_tuples.empty? ? -1 : analyzed_tuples.sum,
            "relpages" => partitions.sum { |partition| partition["relpages"] }
          }
        end

        def ordinary_sizes(table)
          {
            "heap_bytes" => table["heap_bytes"],
            "reltuples" => table["reltuples"].round,
            "relpages" => table["relpages"]
          }
        end

        # A partitioned table that was never analyzed itself takes its statistics from its largest
        # leaf partition. Ties go to the lower name, so the choice does not depend on row order.
        def stats_source(table, leaves, statistics)
          oid = table["table_oid"]

          unless table["partitioned"]
            return StatsSource.new(table["name"], table["reltuples"], statistics.fetch([oid, false], []))
          end

          parent_rows = statistics.fetch([oid, true], [])
          largest = leaves.min_by { |leaf| [-leaf["heap_bytes"], leaf["name"]] }

          return StatsSource.new(table["name"], table["reltuples"], parent_rows) if parent_rows.any? || largest.nil?

          leaf_rows = statistics.fetch([largest["partition_oid"], false], [])
          StatsSource.new(largest["name"], largest["reltuples"], leaf_rows)
        end

        def index_names(indexes, valid:)
          indexes.select { |index| index["valid"] == valid }.map { |index| index["name"] }.sort
        end

        def columns_entry(columns, statistics)
          columns.to_h { |column| [column["name"], column_entry(column, statistics[column["name"]])] }
        end

        def column_entry(column, stats)
          entry = column.slice("type", "typlen", "typalign")
          entry.merge!(column.slice("collation", "collation_provider")) if column["collation"]
          return entry unless stats

          entry["avg_width"] = stats["avg_width"] if column["typlen"].negative?
          entry.merge(stats.slice("null_frac", "n_distinct", "correlation"))
        end
      end
    end
  end
end
