# frozen_string_literal: true

require 'spec_helper'

require_migration!

RSpec.describe DropDeprecatedPathColumnsFromProjectSecretsManagers,
  migration: :gitlab_main_org, feature_category: :secrets_management do
  let(:migration) { described_class.new }
  let(:connection) { migration.connection }
  let(:table_name) { :project_secrets_managers }
  let(:column_constraints) do
    {
      namespace_path: 'check_bbdf5d083f',
      project_path: 'check_36f529abba'
    }
  end

  describe '#up' do
    it 'removes the deprecated path columns and their check constraints', :aggregate_failures do
      column_constraints.each do |column, constraint_name|
        expect(connection.column_exists?(table_name, column)).to be(true)
        expect(migration.check_constraint_exists?(table_name, constraint_name)).to be(true)
      end

      migrate!

      column_constraints.each do |column, constraint_name|
        expect(connection.column_exists?(table_name, column)).to be(false)
        expect(migration.check_constraint_exists?(table_name, constraint_name)).to be(false)
      end
    end
  end

  describe '#down' do
    it 'restores nullable text columns and their original length constraints', :aggregate_failures do
      migrate!
      schema_migrate_down!

      column_constraints.each do |column, constraint_name|
        restored_column = connection.columns(table_name).find { |item| item.name == column.to_s }

        expect(restored_column).to be_present
        expect(restored_column.sql_type).to eq('text')
        expect(restored_column.null).to be(true)
        expect(migration.check_constraint_exists?(table_name, constraint_name)).to be(true)
      end
    end
  end
end
