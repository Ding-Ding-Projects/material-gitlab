# frozen_string_literal: true

module Security
  class DependencyFirewallNamespaceMonitorStat < ::SecApplicationRecord
    include ::Analytics::HasWriteBuffer

    COUNT_COLUMNS = %i[malicious_packages vulnerability_packages license_packages ledger_rows].freeze

    self.write_buffer_options = { class: ::Security::DependencyFirewall::NamespaceMonitorStatWriteBuffer }

    validates :namespace_id, presence: true

    def self.increment!(namespace_id:, category:)
      raise ArgumentError, 'namespace_id must be an integer' unless namespace_id.is_a?(Integer)

      category_value = DependencyFirewallMonitoredPackage.category_value!(category)

      write_buffer.add(namespace_id: namespace_id, category: category_value)

      nil
    end

    def self.upsert_counts!(
      namespace_id:, malicious_packages:, vulnerability_packages:, license_packages:, ledger_rows:)
      upsert(
        {
          namespace_id: namespace_id,
          malicious_packages: malicious_packages,
          vulnerability_packages: vulnerability_packages,
          license_packages: license_packages,
          ledger_rows: ledger_rows
        },
        unique_by: :i_dep_fw_namespace_monitor_stats_unique,
        update_only: COUNT_COLUMNS,
        returning: false
      )

      nil
    end

    def self.each_batch_of_namespace_ids(of:)
      each_batch(column: :namespace_id, of: of) do |batch|
        yield batch.limit(of).pluck(:namespace_id)
      end
    end

    def self.delete_for_namespace(namespace_id)
      where(namespace_id: namespace_id).delete_all
    end
  end
end
