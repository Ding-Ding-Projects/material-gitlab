# frozen_string_literal: true

module Security
  module DependencyFirewall
    module MonitorStats
      class NamespaceRefreshService
        def initialize(group)
          @group = group
        end

        def execute
          counts = DependencyFirewallMonitoredPackage.counts_by_category(group.id)

          DependencyFirewallNamespaceMonitorStat.upsert_counts!(
            namespace_id: group.id,
            malicious_packages: counts.dig('malicious', :packages).to_i,
            vulnerability_packages: counts.dig('vulnerability', :packages).to_i,
            license_packages: counts.dig('license', :packages).to_i,
            ledger_rows: counts.each_value.sum { |count| count[:rows] }
          )

          nil
        end

        private

        attr_reader :group
      end
    end
  end
end
