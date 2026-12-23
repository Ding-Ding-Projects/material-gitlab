# frozen_string_literal: true

require "time"
require "support/database_fixtures"
require "support/pg_adapter"

RSpec.describe Gitlab::Database::UpgradeEstimate::Collector do
  include DatabaseFixtures

  let(:adapter) { PgAdapter.new }
  let(:gitlab_version) { "19.8.0" }
  let(:database_name) { "main" }
  let(:gitlab_schemas) { %w[gitlab_main gitlab_shared] }

  let(:table) { "ue_spec_table" }
  let(:parent) { "ue_spec_parent" }
  let(:leaf_a) { "ue_spec_leaf_a" }
  let(:leaf_b) { "ue_spec_leaf_b" }
  let(:extra_leaf) { "#{DatabaseFixtures::EXTRA_SCHEMA}.#{leaf_a}" }

  let(:table_keys) do
    %w[
      name tablespace heap_bytes reltuples relpages analyzed readable partitioned partitions
      index_names invalid_index_names columns_source columns
    ]
  end

  before(:context) do
    PgAdapter.new.close
  end

  before do
    setup_fixtures
  end

  after do
    teardown_fixtures
    adapter.close
  end

  def collect(source = adapter, **options)
    described_class.new(
      adapter: source, database_name: database_name, gitlab_version: gitlab_version,
      gitlab_schemas: gitlab_schemas, **options
    ).collect
  end

  def collected_tables(source = adapter)
    collect(source).to_h["tables"]
  end

  def table_entry(name, source = adapter)
    collected_tables(source).find { |entry| entry["name"] == name }
  end

  def statistics_of(column)
    column.slice("null_frac", "n_distinct", "correlation")
  end

  def expected_statistics(table_name, column, inherited:)
    stats_of(table_name, column, inherited: inherited).slice("null_frac", "n_distinct", "correlation")
  end

  describe "top-level keys" do
    it "returns a snapshot with the values it was given" do
      before = Time.now.utc.floor
      snapshot = collect
      after = Time.now.utc

      expect(snapshot).to be_a(Gitlab::Database::UpgradeEstimate::Snapshot)
      expect(snapshot.to_h).to include(
        "schema_version" => 1,
        "gitlab_version" => gitlab_version,
        "database_name" => database_name,
        "gitlab_schemas" => gitlab_schemas
      )
      expect(Time.iso8601(snapshot.to_h["collected_at"])).to be_between(before, after)
    end

    [true, false].each do |benchmark|
      it "has a null benchmark with benchmark: #{benchmark}" do
        expect(collect(benchmark: benchmark).to_h).to include("benchmark" => nil)
      end
    end

    it "lists the applied versions in order" do
      newer = "20260102000000"
      older = "20260101000000"
      exec_sql("INSERT INTO schema_migrations (version) VALUES ('#{newer}'), ('#{older}')")

      expect(collect.to_h["applied_versions"]).to eq([older, newer])
    end

    it "has no applied versions when no migration ran" do
      expect(collect.to_h["applied_versions"]).to eq([])
    end
  end

  describe "the keys of the output" do
    let(:column_keys) do
      %w[type typlen typalign collation collation_provider avg_width null_frac n_distinct correlation]
    end

    let(:partition_keys) { %w[name tablespace heap_bytes reltuples relpages] }

    it "has no key outside the format for an analyzed ordinary table and an analyzed partitioned table" do
      create_table(table)
      insert_rows(table, 1..100)
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000)
      insert_rows(leaf_a, 1..100)
      exec_sql("ANALYZE #{table}")
      exec_sql("ANALYZE #{parent}")
      exec_sql("ANALYZE #{leaf_a}")
      output = collect.to_h

      expect(output.keys).to eq(
        %w[
          schema_version gitlab_version database_name gitlab_schemas collected_at
          applied_versions settings tables benchmark
        ]
      )

      [table, parent].each do |name|
        entry = table_entry(name)

        expect(entry.keys).to eq(table_keys)
        expect(entry["partitions"].flat_map(&:keys).uniq - partition_keys).to eq([])
        expect(entry["columns"].values.flat_map(&:keys).uniq - column_keys).to eq([])
      end
    end
  end

  describe "settings" do
    def setting(name)
      query("SELECT current_setting('#{name}') AS value").first["value"]
    end

    def setting_bytes(name)
      query("SELECT pg_size_bytes(current_setting('#{name}')) AS value").first["value"]
    end

    it "reads the settings that drive an index build, in order" do
      settings = collect.to_h["settings"]

      expect(settings.keys).to eq(
        %w[
          server_version_num maintenance_work_mem_bytes max_parallel_maintenance_workers max_parallel_workers
          shared_buffers_bytes effective_cache_size_bytes database_collation database_locale_provider
          database_tablespace data_checksums wal_log_hints default_tablespace temp_tablespaces
        ]
      )
      expect(settings).to include(
        "server_version_num" => setting("server_version_num").to_i,
        "maintenance_work_mem_bytes" => setting_bytes("maintenance_work_mem"),
        "max_parallel_maintenance_workers" => setting("max_parallel_maintenance_workers").to_i,
        "max_parallel_workers" => setting("max_parallel_workers").to_i,
        "shared_buffers_bytes" => setting_bytes("shared_buffers"),
        "effective_cache_size_bytes" => setting_bytes("effective_cache_size"),
        "database_tablespace" => database_tablespace,
        "data_checksums" => setting("data_checksums") == "on",
        "wal_log_hints" => setting("wal_log_hints") == "on",
        "default_tablespace" => "",
        "temp_tablespaces" => ""
      )
    end

    it "reads the collation from datcollate when the database uses libc" do
      expected = query(<<~SQL).first
        SELECT datcollate, datlocprovider FROM pg_database WHERE datname = current_database()
      SQL

      expect(collect.to_h["settings"]).to include(
        "database_collation" => expected["datcollate"],
        "database_locale_provider" => "c"
      )
      expect(expected["datlocprovider"]).to eq("c")
    end

    it "reads the collation from datlocale when the database uses ICU" do
      exec_sql(<<~SQL)
        CREATE DATABASE #{DatabaseFixtures::ICU_DATABASE} TEMPLATE template0 ENCODING 'UTF8'
          LOCALE_PROVIDER icu ICU_LOCALE 'en-US' LC_COLLATE 'C' LC_CTYPE 'C'
      SQL
      icu_adapter = PgAdapter.new(dbname: DatabaseFixtures::ICU_DATABASE)
      create_schema_migrations(icu_adapter)
      datlocale = query(<<~SQL).first["datlocale"]
        SELECT datlocale FROM pg_database WHERE datname = '#{DatabaseFixtures::ICU_DATABASE}'
      SQL

      begin
        expect(collect(icu_adapter).to_h["settings"]).to include(
          "database_collation" => datlocale,
          "database_locale_provider" => "i"
        )
      ensure
        icu_adapter.close
      end
    end

    context "with a default and a temporary tablespace" do
      it "reports both settings" do
        create_in_place_tablespace
        exec_sql("SET default_tablespace = #{DatabaseFixtures::TABLESPACE}")
        exec_sql("SET temp_tablespaces = #{DatabaseFixtures::TABLESPACE}")

        expect(collect.to_h["settings"]).to include(
          "default_tablespace" => DatabaseFixtures::TABLESPACE,
          "temp_tablespaces" => DatabaseFixtures::TABLESPACE
        )
      end
    end
  end

  describe "tables" do
    it "lists the tables ordered by name" do
      create_table("ue_spec_b")
      create_table("ue_spec_a")
      create_partitioned("ue_spec_c")

      names = collected_tables.map { |entry| entry["name"] }

      expect(names.grep(/\Aue_spec_/)).to eq(%w[ue_spec_a ue_spec_b ue_spec_c])
      expect(names).to eq(names.sort)
    end

    it "lists a partition of a schema outside the search path only through its parent" do
      create_table(table)
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000, schema: DatabaseFixtures::EXTRA_SCHEMA)
      create_partition(leaf_b, parent, 1000..2000)

      names = collected_tables.map { |entry| entry["name"] }

      expect(names.grep(/\Aue_spec_/)).to eq([parent, table])
    end

    it "lists only the table an earlier schema of the search path resolves to" do
      create_table(table, schema: DatabaseFixtures::EXTRA_SCHEMA)
      insert_rows("#{DatabaseFixtures::EXTRA_SCHEMA}.#{table}", 1..100)
      create_table(table)
      exec_sql("SET search_path = #{DatabaseFixtures::EXTRA_SCHEMA}, public")

      entries = collected_tables.select { |entry| entry["name"] == table }

      expect(entries.size).to eq(1)
      expect(entries.first["heap_bytes"]).to eq(relation_size("#{DatabaseFixtures::EXTRA_SCHEMA}.#{table}"))
    end

    it "does not list a detached partition of a schema outside the search path" do
      create_table(table)
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000, schema: DatabaseFixtures::EXTRA_SCHEMA)
      exec_sql("ALTER TABLE #{parent} DETACH PARTITION #{extra_leaf}")

      names = collected_tables.map { |entry| entry["name"] }

      expect(names.grep(/\Aue_spec_/)).to eq([parent, table])
      expect(table_entry(parent)["partitions"]).to eq([])
    end
  end

  describe "an ordinary table" do
    before do
      create_table(table)
      insert_rows(table, 1..2000, val: "i")
    end

    context "when it is analyzed" do
      before do
        exec_sql("ANALYZE #{table}")
      end

      it "reports its size, its catalog row estimate and its column statistics" do
        entry = table_entry(table)

        expect(entry).to include(
          "name" => table,
          "tablespace" => database_tablespace,
          "heap_bytes" => relation_size(table),
          "reltuples" => relation_tuples(table).round,
          "relpages" => relation_pages(table),
          "analyzed" => true,
          "readable" => true,
          "partitioned" => false,
          "partitions" => [],
          "columns_source" => table
        )
        expect(entry["heap_bytes"]).to be > 0
        expect(entry.keys).to eq(table_keys)
        expect(statistics_of(entry["columns"]["val"])).to eq(expected_statistics(table, "val", inherited: false))
      end

      it "reports the average width of variable-length columns only" do
        columns = table_entry(table)["columns"]

        expect(columns["note"]["avg_width"]).to eq(stats_of(table, "note", inherited: false)["avg_width"])
        expect(columns["val"]).not_to include("avg_width")
        expect(columns["id"]).not_to include("avg_width")
      end

      it "writes a statistic that pg_stats returns as null as null" do
        blank = table_entry(table)["columns"]["blank"]

        expect(blank).to include("correlation" => nil, "null_frac" => 1.0)
        expect(stats_of(table, "blank", inherited: false)["correlation"]).to be_nil
      end

      it "keeps analyzed true after the statistics counters are reset" do
        exec_sql("SELECT pg_stat_reset_single_table_counters('#{table}'::regclass)")
        last_analyze = query("SELECT last_analyze FROM pg_stat_user_tables WHERE relname = '#{table}'").first

        expect(last_analyze["last_analyze"]).to be_nil
        expect(table_entry(table)).to include("analyzed" => true, "columns_source" => table)
      end

      it "writes only the keys of the format" do
        entry = table_entry(table)

        expect(entry["columns"].keys).to eq(%w[id val note tag flag blank])
        expect(entry["columns"]["note"].keys).to eq(
          %w[type typlen typalign collation collation_provider avg_width null_frac n_distinct correlation]
        )
        expect(entry["columns"]["val"].keys).to eq(%w[type typlen typalign null_frac n_distinct correlation])
      end
    end

    context "when it was never analyzed" do
      it "has no row estimate, no analyzed flag and no statistics keys" do
        entry = table_entry(table)

        expect(entry).to include("reltuples" => -1, "analyzed" => false, "columns_source" => table)
        expect(entry["heap_bytes"]).to eq(relation_size(table))
        expect(entry["columns"]["note"].keys).to eq(%w[type typlen typalign collation collation_provider])
        expect(entry["columns"]["val"].keys).to eq(%w[type typlen typalign])
      end

      it "takes no statistics from an analyzed table next to it" do
        create_table("ue_spec_other")
        insert_rows("ue_spec_other", 1..100)
        exec_sql("ANALYZE ue_spec_other")

        expect(table_entry(table)["columns"]["val"].keys).to eq(%w[type typlen typalign])
      end
    end

    context "when it was analyzed and then emptied" do
      it "is not analyzed although pg_stats still has rows" do
        exec_sql("ANALYZE #{table}")
        exec_sql("TRUNCATE #{table}")

        expect(stats_of(table, "val", inherited: false)).not_to be_nil
        expect(table_entry(table)).to include("reltuples" => -1, "analyzed" => false)
      end
    end

    context "when only vacuum ran" do
      it "is not analyzed although the catalog has a row estimate" do
        exec_sql("VACUUM #{table}")

        expect(relation_tuples(table)).to be >= 0
        expect(table_entry(table)).to include("analyzed" => false, "reltuples" => relation_tuples(table).round)
      end
    end

    context "when another role owns it and the collecting role cannot read it" do
      before do
        create_roles
        exec_sql("ALTER TABLE #{table} OWNER TO #{DatabaseFixtures::OWNER_ROLE}")
        exec_sql("ANALYZE #{table}")
      end

      it "is not readable and not analyzed, but still has a size" do
        as_role(DatabaseFixtures::READER_ROLE) do
          expect(table_entry(table)).to include(
            "readable" => false,
            "analyzed" => false,
            "heap_bytes" => relation_size(table)
          )
        end
      end
    end

    context "when its tablespace is not the default one" do
      it "reports the tablespace" do
        create_in_place_tablespace
        create_table("ue_spec_in_tablespace", tablespace: DatabaseFixtures::TABLESPACE)

        expect(table_entry("ue_spec_in_tablespace")["tablespace"]).to eq(DatabaseFixtures::TABLESPACE)
        expect(table_entry(table)["tablespace"]).to eq(database_tablespace)
      end
    end
  end

  describe "a partitioned table" do
    before do
      create_partitioned(parent)
    end

    context "when it has no partitions" do
      it "has no size, no row estimate and takes its columns from itself" do
        expect(table_entry(parent)).to include(
          "partitioned" => true,
          "partitions" => [],
          "heap_bytes" => 0,
          "relpages" => 0,
          "reltuples" => -1,
          "analyzed" => false,
          "columns_source" => parent
        )
        expect(table_entry(parent)["columns"].keys).to eq(%w[id val note tag flag blank])
      end
    end

    context "when the parent was analyzed" do
      before do
        create_partition(leaf_a, parent, 1..1000)
        create_partition(leaf_b, parent, 1000..3000)
        insert_rows(leaf_a, 1..500, val: "1")
        insert_rows(leaf_b, 1000..2500, val: "i")
        exec_sql("ANALYZE #{parent}")
      end

      it "takes the statistics of the inherited rows of the parent" do
        entry = table_entry(parent)
        parent_stats = expected_statistics(parent, "val", inherited: true)

        expect(parent_stats["n_distinct"]).not_to eq(expected_statistics(leaf_b, "val", inherited: false)["n_distinct"])
        expect(entry).to include("columns_source" => parent, "analyzed" => true)
        expect(statistics_of(entry["columns"]["val"])).to eq(parent_stats)
      end

      it "uses the row estimate of its leaves and not its own" do
        expect(table_entry(parent)["reltuples"]).to eq(relation_tuples(leaf_a).round + relation_tuples(leaf_b).round)
      end
    end

    context "when the parent was analyzed and its partitions were emptied afterwards" do
      it "is analyzed by the catalog row estimate of the parent, not by the sum of its leaves" do
        create_partition(leaf_a, parent, 1..1000)
        insert_rows(leaf_a, 1..100)
        exec_sql("ANALYZE #{parent}")
        exec_sql("TRUNCATE #{leaf_a}")

        expect(relation_tuples(parent)).to be >= 0
        expect(table_entry(parent)).to include("reltuples" => -1, "analyzed" => true, "columns_source" => parent)
      end
    end

    context "when only the partitions were analyzed" do
      before do
        create_partition(leaf_a, parent, 1..1000)
        create_partition(leaf_b, parent, 1000..3000)
        insert_rows(leaf_a, 1..100, val: "1")
        insert_rows(leaf_b, 1000..2500, val: "i")
        exec_sql("ANALYZE #{leaf_a}")
        exec_sql("ANALYZE #{leaf_b}")
      end

      it "takes the statistics of the largest leaf partition" do
        entry = table_entry(parent)

        expect(relation_size(leaf_b)).to be > relation_size(leaf_a)
        expect(entry).to include("columns_source" => leaf_b, "analyzed" => true)
        expect(statistics_of(entry["columns"]["val"])).to eq(expected_statistics(leaf_b, "val", inherited: false))
      end
    end

    context "when the largest leaf partition was never analyzed" do
      it "is not analyzed" do
        create_partition(leaf_a, parent, 1..1000)
        create_partition(leaf_b, parent, 1000..3000)
        insert_rows(leaf_a, 1..100)
        insert_rows(leaf_b, 1000..2500)
        exec_sql("ANALYZE #{leaf_a}")

        expect(table_entry(parent)).to include("columns_source" => leaf_b, "analyzed" => false)
      end
    end

    context "when two leaf partitions have the same size" do
      it "takes the statistics of the first one by name" do
        create_partition(leaf_b, parent, 1..1000)
        create_partition(leaf_a, parent, 1000..2000)
        insert_rows(leaf_b, 1..100)
        insert_rows(leaf_a, 1000..1099)
        exec_sql("ANALYZE #{leaf_b}")
        exec_sql("ANALYZE #{leaf_a}")

        expect(relation_size(leaf_a)).to eq(relation_size(leaf_b))
        expect(table_entry(parent)).to include("columns_source" => leaf_a, "analyzed" => true)
      end
    end

    context "when a leaf partition is in a schema outside the search path" do
      before do
        create_partition(leaf_b, parent, 1..1000)
        create_partition(leaf_a, parent, 1000..3000, schema: DatabaseFixtures::EXTRA_SCHEMA)
        insert_rows(leaf_b, 1..100)
        insert_rows(extra_leaf, 1000..2500)
        exec_sql("ANALYZE #{leaf_b}")
        exec_sql("ANALYZE #{extra_leaf}")
      end

      it "lists the leaves by name with their sizes and sums them up" do
        entry = table_entry(parent)
        sizes = [relation_size(extra_leaf), relation_size(leaf_b)]
        tuples = [relation_tuples(extra_leaf).round, relation_tuples(leaf_b).round]
        pages = [relation_pages(extra_leaf), relation_pages(leaf_b)]

        expect(entry["partitions"]).to eq(
          [
            { "name" => leaf_a, "tablespace" => database_tablespace, "heap_bytes" => sizes[0],
              "reltuples" => tuples[0], "relpages" => pages[0] },
            { "name" => leaf_b, "tablespace" => database_tablespace, "heap_bytes" => sizes[1],
              "reltuples" => tuples[1], "relpages" => pages[1] }
          ]
        )
        expect(entry).to include("heap_bytes" => sizes.sum, "reltuples" => tuples.sum, "relpages" => pages.sum)
      end

      it "reads the statistics of a leaf partition from its own schema" do
        entry = table_entry(parent)

        expect(entry).to include("columns_source" => leaf_a, "analyzed" => true)
        expect(statistics_of(entry["columns"]["val"])).to eq(expected_statistics(extra_leaf, "val", inherited: false))
      end

      it "does not mix in the statistics of a table with the same name in another schema" do
        create_table(leaf_a)
        insert_rows(leaf_a, 1..300, val: "i % 3")
        exec_sql("ANALYZE #{leaf_a}")

        expect(statistics_of(table_entry(parent)["columns"]["val"]))
          .to eq(expected_statistics(extra_leaf, "val", inherited: false))
        expect(statistics_of(table_entry(leaf_a)["columns"]["val"]))
          .to eq(expected_statistics(leaf_a, "val", inherited: false))
      end
    end

    context "when only some leaf partitions were analyzed" do
      it "sums the row estimate of the analyzed ones" do
        create_partition(leaf_a, parent, 1..1000)
        create_partition(leaf_b, parent, 1000..2000)
        insert_rows(leaf_a, 1..100)
        insert_rows(leaf_b, 1000..1500)
        exec_sql("ANALYZE #{leaf_a}")

        expect(relation_tuples(leaf_b)).to eq(-1)
        expect(table_entry(parent)["reltuples"]).to eq(relation_tuples(leaf_a).round)
      end
    end

    context "when no leaf partition was analyzed" do
      it "has no row estimate" do
        create_partition(leaf_a, parent, 1..1000)
        insert_rows(leaf_a, 1..100)

        expect(table_entry(parent)).to include("reltuples" => -1, "analyzed" => false)
      end
    end

    context "when a partition is partitioned itself" do
      it "lists the leaf partitions only" do
        middle = "ue_spec_middle"
        create_partition(middle, parent, 1..1000, partitioned: true)
        create_partition(leaf_b, middle, 1..500)
        create_partition(leaf_a, parent, 1000..2000)
        insert_rows(leaf_b, 1..100)
        insert_rows(leaf_a, 1000..1100)

        entry = table_entry(parent)

        expect(entry["partitions"].map { |partition| partition["name"] }).to eq([leaf_a, leaf_b])
        expect(entry["heap_bytes"]).to eq(relation_size(leaf_a) + relation_size(leaf_b))
        expect(collected_tables.map { |t| t["name"] }).not_to include(middle)
      end
    end

    context "when the partitioned table is in a tablespace" do
      it "reports the tablespace of the table and not the one of its partition" do
        exec_sql("DROP TABLE #{parent}")
        create_in_place_tablespace
        create_partitioned(parent, tablespace: DatabaseFixtures::TABLESPACE)
        create_partition(leaf_a, parent, 1..1000, tablespace: DatabaseFixtures::TABLESPACE)
        create_partition(leaf_b, parent, 1000..2000, tablespace: database_tablespace)

        entry = table_entry(parent)

        expect(entry["tablespace"]).to eq(DatabaseFixtures::TABLESPACE)
        expect(entry["partitions"].map { |partition| partition["tablespace"] })
          .to eq([DatabaseFixtures::TABLESPACE, database_tablespace])
      end
    end

    context "when a partition is in a tablespace" do
      it "reports the tablespace of the partition and of the others" do
        create_in_place_tablespace
        create_partition(leaf_a, parent, 1..1000, tablespace: DatabaseFixtures::TABLESPACE)
        create_partition(leaf_b, parent, 1000..2000)

        entry = table_entry(parent)

        expect(entry["tablespace"]).to eq(database_tablespace)
        expect(entry["partitions"].map { |partition| partition["tablespace"] })
          .to eq([DatabaseFixtures::TABLESPACE, database_tablespace])
      end
    end
  end

  describe "readability of a partitioned table" do
    it "is not readable for a role without privileges, but its partitions are still sized" do
      create_roles
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000)
      insert_rows(leaf_a, 1..100)
      exec_sql("ANALYZE #{parent}")
      exec_sql("ALTER TABLE #{parent} OWNER TO #{DatabaseFixtures::OWNER_ROLE}")

      as_role(DatabaseFixtures::READER_ROLE) do
        expect(table_entry(parent)).to include(
          "readable" => false,
          "analyzed" => false,
          "heap_bytes" => relation_size(leaf_a)
        )
      end
    end
  end

  describe "indexes" do
    it "lists the valid indexes of a table sorted and the failed one as invalid" do
      create_table(table)
      insert_rows(table, 1..10, val: "1")
      exec_sql("CREATE INDEX ue_spec_idx_b ON #{table} (id)")
      exec_sql("CREATE INDEX ue_spec_idx_a ON #{table} (note)")
      expect { exec_sql("CREATE UNIQUE INDEX CONCURRENTLY ue_spec_idx_dup ON #{table} (val)") }
        .to raise_error(PG::UniqueViolation)

      expect(table_entry(table)).to include(
        "index_names" => %w[ue_spec_idx_a ue_spec_idx_b],
        "invalid_index_names" => %w[ue_spec_idx_dup]
      )
    end

    it "lists the indexes of a partitioned table and not those of its partitions" do
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000)
      exec_sql("CREATE INDEX ue_spec_idx_b ON #{parent} (id)")
      exec_sql("CREATE INDEX ue_spec_idx_a ON #{parent} (note)")
      exec_sql("CREATE INDEX ue_spec_idx_only ON ONLY #{parent} (val)")

      expect(table_entry(parent)).to include(
        "index_names" => %w[ue_spec_idx_a ue_spec_idx_b],
        "invalid_index_names" => %w[ue_spec_idx_only]
      )
    end
  end

  describe "columns" do
    before do
      create_table(table)
      create_partitioned(parent)
    end

    it "reports the length and alignment of the type, also on a partitioned table" do
      [table, parent].each do |name|
        columns = table_entry(name)["columns"]

        expect(columns["val"]).to include("type" => "int4", "typlen" => 4, "typalign" => "i")
        expect(columns["id"]).to include("type" => "int8", "typlen" => 8, "typalign" => "d")
        expect(columns["note"]).to include("type" => "text", "typlen" => -1, "typalign" => "i")
        expect(columns["flag"]).to include("type" => "bool", "typlen" => 1, "typalign" => "c")
      end
    end

    it "reports the default and an explicit collation, also on a partitioned table" do
      [table, parent].each do |name|
        columns = table_entry(name)["columns"]

        expect(columns["note"]).to include("collation" => "default", "collation_provider" => "d")
        expect(columns["tag"]).to include("collation" => "C", "collation_provider" => "c")
      end
    end

    it "has no collation keys for a column that cannot be collated, also on a partitioned table" do
      [table, parent].each do |name|
        expect(table_entry(name)["columns"]["id"].keys).to eq(%w[type typlen typalign])
      end
    end

    it "leaves out a dropped column" do
      exec_sql("ALTER TABLE #{table} DROP COLUMN blank")

      expect(table_entry(table)["columns"].keys).to eq(%w[id val note tag flag])
    end
  end

  describe "the queries it runs" do
    let(:spy_class) do
      Class.new do
        attr_reader :calls

        def initialize(adapter)
          @adapter = adapter
          @calls = []
          @depth = 0
        end

        def select_all(sql)
          calls << { sql: sql, in_transaction: @depth > 0 }
          @adapter.select_all(sql)
        end

        def read_only_transaction(&block)
          @depth += 1
          @adapter.read_only_transaction(&block)
        ensure
          @depth -= 1
        end
      end
    end

    def calls_for(table_count)
      create_partitioned(parent)
      create_partition(leaf_a, parent, 1..1000)
      (table_count - 1).times { |i| create_table("ue_spec_table_#{i}") }

      spy = spy_class.new(adapter)
      collect(spy)
      spy.calls
    end

    it "runs as many queries for one table as for three, all in one read-only transaction" do
      one = calls_for(1)
      exec_sql("DROP TABLE #{parent}")
      three = calls_for(3)

      expect(one).not_to be_empty
      expect(three.size).to eq(one.size)
      expect(three.map { |call| call[:in_transaction] }).to all(be(true))
    end
  end
end
