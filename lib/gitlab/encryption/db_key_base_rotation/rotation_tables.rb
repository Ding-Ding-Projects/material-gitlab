# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The tables a rotation re-encrypts, by key family, in the order {Database::DbKeyBaseReencryptionPlannerWorker}
      # enqueues them: sensitive tables first, then tables with encrypted tokens, the others, the files, and
      # {LAST_TABLES}.
      class RotationTables
        # The key family of a planner run without one, as scheduled before there was more than one. See {KeyFamily}.
        DEFAULT_KEY_FAMILY = 'db_key_base'

        # Most sensitive first, so that a partial run covers them. By key family.
        FIRST_TABLES = {
          'db_key_base' => %w[
            application_settings
            ci_variables
            ci_group_variables
            ci_instance_variables
            ci_pipeline_schedule_variables
            integrations
            issue_tracker_data
            jira_tracker_data
            zentao_tracker_data
            slack_integrations
            web_hooks
          ].freeze,
          # Signing keys and the OpenBao recovery key, then credentials to other systems
          'active_record_encryption' => %w[
            application_settings
            secrets_management_recovery_keys
            cloud_connector_keys
            packages_conan_jwt_signing_keys
            supply_chain_signing_certificates
            import_user_credentials
            import_offline_configurations
            dependency_proxy_group_settings
            virtual_registries_container_upstreams
            virtual_registries_packages_maven_upstreams
            virtual_registries_packages_npm_upstreams
            ai_compliance_anthropic_integrations
            ai_catalog_mcp_servers
            ai_catalog_mcp_servers_users
            observability_group_o11y_settings
            web_hooks
          ].freeze
        }.freeze

        # Huge and low value, so they come last. By key family.
        LAST_TABLES = {
          'db_key_base' => %w[ci_job_variables p_ci_pipeline_variables].freeze,
          # Unlike the job tokens of `p_ci_builds`, job inputs can't be skipped: retrying an old job reads them
          'active_record_encryption' => %w[ci_pipeline_schedule_inputs p_ci_job_inputs].freeze
        }.freeze

        # By key family. A job token is only accepted while its build runs, and new builds get the current key, so
        # old tokens age out. Walking billions of builds to find the few that hold one costs far too much.
        SKIPPED_TABLES = {
          'db_key_base' => %w[p_ci_builds].freeze,
          'active_record_encryption' => [].freeze
        }.freeze

        # The groups of tables, in the order they're enqueued. Tokens are credentials, and files are slow.
        GROUP_ORDER = %i[first tokens other_rows files last].freeze

        class << self
          # @raise [ArgumentError] when the key family is unknown, or when a table has no column or file encrypted
          #   with its keys, or is skipped
          def in_order(table_names = nil, key_family: DEFAULT_KEY_FAMILY)
            family = KeyFamily.find!(key_family)
            skipped_tables = SKIPPED_TABLES.fetch(family.name)
            row_tables = Registry.tables(key_family: family.name).reject { |table| skipped_tables.include?(table.name) }
            file_tables = family.files? ? FileTable.tables : []
            tables = (row_tables + file_tables).sort_by { |table| sort_key(table, family.name) }
            return tables if table_names.nil?

            skipped_names = table_names & skipped_tables
            if skipped_names.any?
              raise ArgumentError, "#{skipped_names.join(', ')} is not re-encrypted: its tokens age out"
            end

            unknown_names = table_names - tables.map(&:name)
            if unknown_names.any?
              raise ArgumentError, "No column or file encrypted with #{family.name} in #{unknown_names.join(', ')}"
            end

            tables.select { |table| table_names.include?(table.name) }
          end

          private

          def sort_key(table, key_family)
            table_group = group(table, key_family)
            listed = {
              first: FIRST_TABLES.fetch(key_family),
              files: FileTable::DEFINITIONS.keys,
              last: LAST_TABLES.fetch(key_family)
            }.fetch(table_group, [])

            [GROUP_ORDER.index(table_group), listed.index(table.name) || 0, table.name]
          end

          def group(table, key_family)
            return :files if table.is_a?(FileTable)
            return :first if FIRST_TABLES.fetch(key_family).include?(table.name)
            return :last if LAST_TABLES.fetch(key_family).include?(table.name)
            return :tokens if table.encrypted_columns.any?(TokenColumn)

            :other_rows
          end
        end
      end
    end
  end
end
