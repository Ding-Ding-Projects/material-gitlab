# frozen_string_literal: true

module Security
  module DependencyFirewall
    class RefreshNamespaceMonitorStatsWorker
      include ApplicationWorker
      prepend ::Geo::SkipSecondary

      data_consistency :sticky
      feature_category :dependency_firewall
      urgency :low
      idempotent!
      deduplicate :until_executed, if_deduplicated: :reschedule_once, including_scheduled: true, ttl: 2.hours
      concurrency_limit -> { 5 }
      defer_on_database_health_signal :gitlab_sec,
        [:dependency_firewall_monitored_packages, :dependency_firewall_namespace_monitor_stats], 1.minute

      def perform(namespace_id)
        group = Group.find_by_id(namespace_id)

        if group.nil?
          DependencyFirewallNamespaceMonitorStat.delete_for_namespace(namespace_id)
          return
        end

        return if group.deletion_in_progress?

        MonitorStats::NamespaceRefreshService.new(group).execute

        nil
      end
    end
  end
end
