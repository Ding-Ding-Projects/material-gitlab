# frozen_string_literal: true

require "json"

module Gitlab
  module Database
    module UpgradeEstimate
      # The state of one database that the estimate needs, as written to and read from JSON.
      class Snapshot
        SCHEMA_VERSION = 1
        KEYS = %w[
          schema_version gitlab_version database_name gitlab_schemas collected_at
          applied_versions settings tables benchmark
        ].freeze

        SchemaVersionError = Class.new(StandardError)

        def self.load(path_or_hash)
          new(path_or_hash.is_a?(String) ? JSON.parse(File.read(path_or_hash)) : path_or_hash)
        end

        def initialize(data)
          found = data["schema_version"]

          unless found == SCHEMA_VERSION
            raise SchemaVersionError, "Snapshot schema_version is #{found.inspect}, expected #{SCHEMA_VERSION}"
          end

          @data = data
        end

        def to_h
          KEYS.to_h { |key| [key, data.fetch(key)] }
        end

        def write(path)
          File.write(path, "#{JSON.pretty_generate(to_h)}\n")
        end

        private

        attr_reader :data
      end
    end
  end
end
