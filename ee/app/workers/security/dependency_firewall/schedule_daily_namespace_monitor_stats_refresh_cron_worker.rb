# frozen_string_literal: true

module Security
  module DependencyFirewall
    class ScheduleDailyNamespaceMonitorStatsRefreshCronWorker
      include ApplicationWorker
      include CronjobQueue

      idempotent!
      data_consistency :sticky
      feature_category :dependency_firewall

      BATCH_SIZE = 1000

      def perform
        scheduled_count = 0

        Security::DependencyFirewallNamespaceMonitorStat.each_batch_of_namespace_ids(of: BATCH_SIZE) do |namespace_ids|
          groups_by_id = Group.id_in(namespace_ids).with_route.index_by(&:id)

          ::Security::DependencyFirewall::RefreshNamespaceMonitorStatsWorker.bulk_perform_async_with_contexts(
            namespace_ids,
            arguments_proc: ->(namespace_id) { [namespace_id] },
            context_proc: ->(namespace_id) { { namespace: groups_by_id[namespace_id] } }
          )
          scheduled_count += namespace_ids.size
        end

        log_extra_metadata_on_done(:scheduled_namespaces, scheduled_count)

        nil
      end
    end
  end
end
