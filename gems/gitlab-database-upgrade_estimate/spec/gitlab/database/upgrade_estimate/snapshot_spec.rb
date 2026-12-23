# frozen_string_literal: true

require "json"
require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::Snapshot do
  let(:data) do
    {
      "schema_version" => 1,
      "gitlab_version" => "19.8.0",
      "database_name" => "main",
      "gitlab_schemas" => %w[gitlab_main gitlab_shared],
      "collected_at" => "2026-12-17T10:00:00Z",
      "applied_versions" => %w[20260101000000 20260101000001],
      "settings" => { "server_version_num" => 170008 },
      "tables" => [{ "name" => "ci_builds", "partitions" => [] }],
      "benchmark" => nil
    }
  end

  let(:format_keys) do
    %w[
      schema_version gitlab_version database_name gitlab_schemas collected_at
      applied_versions settings tables benchmark
    ]
  end

  let(:dir) { Dir.mktmpdir }
  let(:path) { File.join(dir, "snapshot.json") }

  after do
    FileUtils.remove_entry(dir)
  end

  describe ".load" do
    it "reads the snapshot from a file path" do
      File.write(path, JSON.generate(data))

      expect(described_class.load(path).to_h).to eq(data)
    end

    it "reads the snapshot from a hash" do
      expect(described_class.load(data).to_h).to eq(data)
    end

    it "raises when the schema version is not the supported one" do
      expect { described_class.load(data.merge("schema_version" => 2)) }
        .to raise_error(described_class::SchemaVersionError, /2.*expected 1/)
    end

    it "raises when the schema version is missing" do
      expect { described_class.load(data.except("schema_version")) }
        .to raise_error(described_class::SchemaVersionError, /nil.*expected 1/)
    end
  end

  describe "#to_h" do
    it "returns the keys of the format in order" do
      expect(described_class.load(data.to_a.reverse.to_h).to_h.keys).to eq(format_keys)
    end
  end

  describe "#write" do
    it "writes pretty JSON with a trailing newline that loads back to an equal hash" do
      snapshot = described_class.load(data)

      snapshot.write(path)

      expect(File.read(path)).to eq("#{JSON.pretty_generate(data)}\n")
      expect(described_class.load(path).to_h).to eq(snapshot.to_h)
    end
  end
end
