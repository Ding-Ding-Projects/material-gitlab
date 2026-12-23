# frozen_string_literal: true

module Gitlab
  module Database
    module UpgradeEstimate
      class MigrationClassifier
        # One entry of `index_operations`: an index that a helper call builds. The index of a reference is
        # on the column `<name>_id`, and on `<name>_type` before it for a polymorphic reference. The index of
        # a column (`t.bigint :id, index: true`) is on that column.
        class IndexOperation
          UNRESOLVED = Source::UNRESOLVED
          OPTION_DEFAULTS = { "using" => "btree", "opclass" => nil, "unique" => false, "where" => nil,
                              "include" => [] }.freeze
          HELPERS_WITH_DEFAULT_NAME = %i[add_concurrent_index add_index t.index].freeze
          # Rails gives a reference the name with the hash only when it adds the index to an existing table,
          # not in `create_table`, and only over this size in bytes.
          MAX_REFERENCE_NAME_SIZE = 62
          HASH_SIZE = 10

          # A reference call takes several names, such as `t.references :author, :reviewer, index: true`, and
          # builds an index for each.
          def self.for_call(source, call)
            return [new(source, call)] unless REFERENCE_HELPERS.include?(call.name)

            names = call.arguments.drop(1)
            options = names.pop if names.last.is_a?(Prism::KeywordHashNode) || names.last.is_a?(Prism::HashNode)
            return [new(source, call)] if names.size < 2

            names.map { |name| new(source, call, argument: name, options: options) }
          end

          def self.column?(call)
            call.table && [*INDEX_HELPERS, *REFERENCE_HELPERS, *NON_COLUMN_HELPERS].none?(call.name)
          end

          def initialize(source, call, argument: call.arguments[1], options: call.arguments[2])
            table, _, *rest = call.arguments

            @call = call
            @table = source.resolve(table)

            if reference?
              initialize_reference(source.resolve(argument), source.resolve_options(options))
            elsif column?
              initialize_column(source, argument, rest)
            else
              @column_argument = source.resolve(argument)
              @columns = Array(@column_argument)
              @options = source.resolve_options(options)
            end
          end

          def index?
            !(reference? || column?) || !@index_disabled
          end

          def added_columns
            return [] unless reference? && !call.created && @type.is_a?(String)
            return [] unless table_resolved? && columns_resolved?

            types = @polymorphic ? ["string", @type] : [@type]

            types.zip(columns).map { |type, column| { table: table, column: column, type: type } }
          end

          def to_h
            {
              helper: call.name.to_s,
              table: (table if table_resolved?),
              index_name: index_name,
              columns: columns_resolved? ? columns : [],
              expression: expression?,
              using: option("using").to_s.downcase,
              opclass: option("opclass"),
              unique: option("unique"),
              where: where,
              include: Array(option("include")),
              resolved: resolved?,
              conditional: call.conditional
            }
          end

          private

          attr_reader :call, :table, :column_argument, :columns, :options

          def reference?
            REFERENCE_HELPERS.include?(call.name)
          end

          def column?
            self.class.column?(call)
          end

          def initialize_column(source, name, rest)
            options = source.resolve_options(rest.empty? ? name : rest.last)
            name = source.resolve(name) if single_column?(rest)
            @index_disabled = !options["index"] unless options.equal?(UNRESOLVED)
            return initialize_unresolved_column unless name.is_a?(String) && !options.equal?(UNRESOLVED)

            @column_argument = name
            @columns = [name]
            @options = index_options(options["index"])
          end

          def single_column?(rest)
            rest.size == (call.name == :"t.column" ? 2 : 1)
          end

          def initialize_unresolved_column
            @column_argument = @columns = [UNRESOLVED]
            @options = UNRESOLVED
          end

          def initialize_reference(name, options)
            unless options.equal?(UNRESOLVED)
              index = options.fetch("index", true)
              @index_disabled = !index
            end

            return initialize_unresolved_reference if options.equal?(UNRESOLVED) || name.equal?(UNRESOLVED)

            @reference = name
            @type = options.fetch("type", "bigint")
            @polymorphic = options.fetch("polymorphic", false)
            @column_argument = reference_columns
            @columns = @column_argument
            @options = index_options(index)
          end

          def index_options(index)
            return UNRESOLVED if index.equal?(UNRESOLVED)

            index.is_a?(Hash) ? index : {}
          end

          def initialize_unresolved_reference
            @column_argument = @columns = [UNRESOLVED]
            @options = UNRESOLVED
          end

          def reference_columns
            return [UNRESOLVED] unless @reference.is_a?(String) && !@polymorphic.equal?(UNRESOLVED)

            [("#{@reference}_type" if @polymorphic), "#{@reference}_id"].compact
          end

          def resolved?
            table_resolved? && columns_resolved? && options_resolved?
          end

          def table_resolved?
            table.is_a?(String)
          end

          def columns_resolved?
            columns.any? && columns.all?(String)
          end

          def options_resolved?
            !options.equal?(UNRESOLVED) && OPTION_DEFAULTS.each_key.none? { |key| options[key].equal?(UNRESOLVED) }
          end

          # @note Rails takes a column string with a character outside `\w` as an expression.
          def expression?
            column_argument.is_a?(String) && column_argument.match?(/\W/)
          end

          def option(key)
            return OPTION_DEFAULTS[key] if options.equal?(UNRESOLVED) || options[key].equal?(UNRESOLVED)

            options[key].nil? ? OPTION_DEFAULTS[key] : options[key]
          end

          def where
            condition = option("where")

            condition.strip if condition.is_a?(String)
          end

          def index_name
            return if options.equal?(UNRESOLVED)

            if options["name"].nil?
              default_index_name
            elsif options["name"].is_a?(String)
              options["name"]
            end
          end

          # The name Rails gives in `ActiveRecord::Migration[6.1]`, the version GitLab migrations use.
          def default_index_name
            return unless table_resolved? && columns_resolved? && !options.equal?(UNRESOLVED)

            if reference?
              reference_index_name
            elsif HELPERS_WITH_DEFAULT_NAME.include?(call.name) || column?
              suffix = expression? ? columns.first.scan(/\w+/).join("_") : columns.join("_and_")

              "index_#{table}_on_#{suffix}"
            end
          end

          # A polymorphic reference is named after the reference, and the others after the column. Rails
          # replaces a name over its size by `idx_on_<column>_<hash>`, except in `create_table`.
          def reference_index_name
            return "index_#{table}_on_#{@reference}" if @polymorphic

            name = "index_#{table}_on_#{@reference}_id"
            return name if name.bytesize <= MAX_REFERENCE_NAME_SIZE || call.created

            hash = "_#{OpenSSL::Digest::SHA256.hexdigest(name)[0, HASH_SIZE]}"

            "#{"idx_on_#{@reference}_id".byteslice(0, MAX_REFERENCE_NAME_SIZE - hash.size).scrub('')}#{hash}"
          end
        end
      end
    end
  end
end
