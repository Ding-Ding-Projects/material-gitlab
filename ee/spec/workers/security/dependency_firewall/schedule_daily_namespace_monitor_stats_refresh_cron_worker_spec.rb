# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::ScheduleDailyNamespaceMonitorStatsRefreshCronWorker,
  feature_category: :dependency_firewall do
  let_it_be(:group) { create(:group) }
  let_it_be(:other_group) { create(:group) }
  let_it_be(:group_without_stats) { create(:group) }

  let(:refresh_worker) { Security::DependencyFirewall::RefreshNamespaceMonitorStatsWorker }

  subject(:worker) { described_class.new }

  def create_stat_row(namespace, **attributes)
    create(:dependency_firewall_namespace_monitor_stat, namespace_id: namespace.id, **attributes)
  end

  it_behaves_like 'an idempotent worker' do
    before do
      create_stat_row(group, malicious_packages: 4, ledger_rows: 5)
    end

    it 'recounts the figures of the group' do
      perform_idempotent_work

      expect(Security::DependencyFirewallNamespaceMonitorStat.where(namespace_id: group.id)
        .pluck(:malicious_packages, :ledger_rows)).to contain_exactly([0, 0])
    end
  end

  it 'schedules each namespace once, in batches, with its group as log context',
    :aggregate_failures, :clean_gitlab_redis_queues_metadata do
    stub_const("#{described_class}::BATCH_SIZE", 2)
    [group, other_group].each { |namespace| create_stat_row(namespace) }
    create(:dependency_firewall_namespace_monitor_stat, namespace_id: non_existing_record_id)

    expect(worker).to receive(:log_extra_metadata_on_done).with(:scheduled_namespaces, 3)
    expect(refresh_worker).to receive(:bulk_perform_async_with_contexts).twice.and_call_original

    worker.perform

    expect(refresh_worker.jobs.map { |job| [job['args'], job['meta.root_namespace']] }).to contain_exactly(
      [[group.id], group.path], [[other_group.id], other_group.path], [[non_existing_record_id], nil]
    )
  end

  it 'schedules nothing when there are no figures rows', :aggregate_failures do
    expect(worker).to receive(:log_extra_metadata_on_done).with(:scheduled_namespaces, 0)
    expect(refresh_worker).not_to receive(:bulk_perform_async_with_contexts)

    worker.perform
  end
end
