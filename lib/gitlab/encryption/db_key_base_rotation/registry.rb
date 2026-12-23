# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # Every table with columns that the keys of a {KeyFamily} encrypt: attr_encrypted attributes and encrypted
      # token fields for `db_key_base`, `encrypts` attributes for `active_record_encryption`.
      #
      # STI subclasses and models sharing a table are merged, so each row is rewritten once.
      class Registry
        DefinitionMismatchError = Class.new(StandardError)

        # Background migration models are stripped-down copies frozen in time, so they must not become
        # the model a table is queried with.
        BACKGROUND_MIGRATION_MODEL = /\A(EE::)?Gitlab::BackgroundMigration::/

        # @return [Array<Table>] the tables, by name
        # @raise [ArgumentError] when the key family is unknown
        def self.tables(key_family: 'db_key_base')
          new(key_family: key_family).tables
        end

        # @raise [ArgumentError] when the key family is unknown
        def initialize(key_family: 'db_key_base')
          @key_family = KeyFamily.find!(key_family)
        end

        # @return [Array<Table>]
        def tables
          Rails.application.eager_load! unless Rails.application.config.eager_load

          tables_by_name.sort.map { |name, entry| Table.new(name, entry[:model], entry[:columns].values) }
        end

        private

        attr_reader :key_family

        def tables_by_name
          models.each_with_object({}) do |model, tables|
            columns = key_family.encrypted_columns(model)
            next if columns.empty?

            entry = tables[model.table_name] ||= { model: model.base_class, columns: {} }
            columns.each { |column| merge_column(entry[:columns], model, column) }
          end
        end

        def merge_column(table_columns, model, column)
          existing = table_columns[column.columns]

          if existing.nil?
            table_columns[column.columns] = column
          elsif existing.definition != column.definition
            raise DefinitionMismatchError,
              "#{model.name} encrypts #{model.table_name}.#{column.columns.first} differently from another model"
          end
        end

        def models
          ApplicationRecord.descendants.reject do |model|
            model.abstract_class? || model.name.nil? || model.name.match?(BACKGROUND_MIGRATION_MODEL)
          end
        end
      end
    end
  end
end
