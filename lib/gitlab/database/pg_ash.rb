# frozen_string_literal: true

module Gitlab
  module Database
    # pg_ash (Active Session History for PostgreSQL)
    module PgAsh
      SCHEMA_NAME = 'ash'

      # Version stamped into ash.config.version by the vendored script. scripts/vendor-pg-ash updates it.
      VENDORED_VERSION = '2.0'

      INSTALL_SQL_PATH = 'db/pg_ash/sql/ash-install-standalone.sql'

      # @note It runs its own transaction, so send it as one query in autocommit mode. It raises SQLSTATE 25001
      #   inside a transaction that already has a transaction ID, and commits one that has none.
      def self.install_sql
        File.read(Rails.root.join(INSTALL_SQL_PATH))
      end

      # @note pg_ash's tables are absent from the gitlab_schema dictionary, so these analyzers raise on a
      #   statement that names one, which production reports as an error.
      # @param connection [ActiveRecord::ConnectionAdapters::AbstractAdapter]
      # @param sql [String]
      # @return [PG::Result]
      def self.execute(connection, sql)
        Gitlab::Database::QueryAnalyzers::RestrictAllowedSchemas.with_suppressed do
          Gitlab::Database::QueryAnalyzers::GitlabSchemasValidateConnection.with_suppressed do
            Gitlab::Database::QueryAnalyzers::PreventCrossDatabaseModification.with_suppressed do
              Gitlab::Database::QueryAnalyzers::GitlabSchemasMetrics.with_suppressed do
                connection.execute(sql)
              end
            end
          end
        end
      end
    end
  end
end
