# frozen_string_literal: true

require_relative "migration_classifier/source"
require_relative "migration_classifier/call_walker"
require_relative "migration_classifier/index_operation"

module Gitlab
  module Database
    module UpgradeEstimate
      # Returns the manifest entry of one migration file. It reads the file as a syntax tree and never
      # loads or runs the migration. The entry has the index builds of INDEX_HELPERS and REFERENCE_HELPERS and
      # the tables and columns that the migration adds, so far:
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/645153
      class MigrationClassifier
        Error = Class.new(StandardError)
        ParseError = Class.new(Error)

        KINDS = { "migrate" => "regular", "post_migrate" => "post_deploy" }.freeze
        INDEX_HELPERS = %i[add_concurrent_index add_concurrent_partitioned_index add_index t.index].freeze
        # A reference adds a column, and an index on it unless `index: false`.
        REFERENCE_HELPERS = %i[add_reference add_belongs_to t.references t.belongs_to].freeze
        # A call of the block variable of `create_table` or `change_table` with `index:` is a column, such as
        # `t.bigint :id, index: true`, unless it is one of these, which build no index. The column methods are not
        # listed, so that the ones that Rails or GitLab add later count.
        NON_COLUMN_HELPERS = %i[
          t.remove t.remove_references t.remove_belongs_to t.remove_index t.remove_timestamps t.remove_foreign_key
          t.change t.change_default t.change_null t.change_comment t.rename t.rename_index
          t.foreign_key t.check_constraint t.remove_check_constraint t.validate_check_constraint
          t.unique_constraint t.remove_unique_constraint t.exclusion_constraint t.remove_exclusion_constraint
          t.column_exists? t.index_exists? t.foreign_key_exists? t.check_constraint_exists?
        ].freeze
        KNOWN_HELPERS = [*INDEX_HELPERS, *REFERENCE_HELPERS, :create_table, :add_column].freeze

        def initialize(path)
          @path = path
        end

        def classify
          source = Source.new(path)
          calls = CallWalker.new(source).calls

          {
            version: File.basename(path)[/\A\d+/],
            name: source.class_name,
            kind: kind,
            milestone: source.class_call_value(:milestone),
            gitlab_schema: source.class_call_value(:restrict_gitlab_migration, option: "gitlab_schema"),
            creates_tables: creates_tables(source, calls),
            adds_columns: adds_columns(source, calls),
            index_operations: index_operations(source, calls)
          }
        end

        private

        attr_reader :path

        def kind
          directory = File.basename(File.dirname(path))

          KINDS.fetch(directory) { raise Error, "#{path}: not in a `migrate` or `post_migrate` directory" }
        end

        def creates_tables(source, calls)
          calls.select { |call| call.name == :create_table }
            .filter_map { |call| source.resolve(call.arguments.first) }
            .grep(String)
        end

        # A column of a table or a name that cannot be read from the tree is left out.
        def adds_columns(source, calls)
          calls.flat_map do |call|
            if call.name == :add_column
              added_column(source, call)
            elsif REFERENCE_HELPERS.include?(call.name)
              IndexOperation.for_call(source, call).flat_map(&:added_columns)
            else
              []
            end
          end
        end

        def added_column(source, call)
          table, column, type = call.arguments.first(3).map { |argument| source.resolve(argument) }

          [table, column, type].all?(String) ? [{ table: table, column: column, type: type }] : []
        end

        def index_operations(source, calls)
          helpers = [*INDEX_HELPERS, *REFERENCE_HELPERS]

          calls.select { |call| IndexOperation.column?(call) || helpers.include?(call.name) }
            .flat_map { |call| IndexOperation.for_call(source, call) }
            .select(&:index?)
            .map(&:to_h)
        end
      end
    end
  end
end
