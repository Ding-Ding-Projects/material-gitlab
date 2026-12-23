# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::RefreshNamespaceMonitorStatsWorker, feature_category: :dependency_firewall do
  include EE::GeoHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:refresh_service) { Security::DependencyFirewall::MonitorStats::NamespaceRefreshService }
  let(:stats) { Security::DependencyFirewallNamespaceMonitorStat }

  it 'declares deduplication until executed with one reschedule, and a concurrency limit of 5', :aggregate_failures do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
    expect(described_class.get_deduplication_options).to include(
      if_deduplicated: :reschedule_once,
      including_scheduled: true
    )
    expect(described_class.get_concurrency_limit).to eq(5)
  end

  it 'defers on database health for the Monitor mode tables', :aggregate_failures do
    expect(described_class.database_health_check_attrs).to include(
      gitlab_schema: :gitlab_sec,
      tables: [:dependency_firewall_monitored_packages, :dependency_firewall_namespace_monitor_stats],
      delay_by: 1.minute
    )
    expect(described_class.defer_on_database_health_signal?).to be(true)
  end

  describe '#perform' do
    subject(:perform) { described_class.new.perform(group.id) }

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [group.id] }
    end

    it 'gives the same figures when run twice', :aggregate_failures do
      create(:dependency_firewall_monitored_package, project_id: project.id, namespace_id: group.id)
      create(:dependency_firewall_namespace_monitor_stat, namespace_id: group.id, malicious_events: 3)

      described_class.new.perform(group.id)
      first_run = stats.find_by!(namespace_id: group.id).attributes.except('updated_at')
      described_class.new.perform(group.id)

      expect(stats.find_by!(namespace_id: group.id).attributes.except('updated_at')).to eq(first_run)
      expect(first_run).to include('malicious_packages' => 1, 'ledger_rows' => 1, 'malicious_events' => 3)
    end

    it 'deletes the figures row of a group that does not exist and raises nothing', :aggregate_failures do
      create(:dependency_firewall_namespace_monitor_stat, namespace_id: non_existing_record_id)
      expect(refresh_service).not_to receive(:new)

      expect { described_class.new.perform(non_existing_record_id) }.not_to raise_error

      expect(stats.where(namespace_id: non_existing_record_id)).not_to exist
    end

    it 'leaves a group that is being deleted untouched', :aggregate_failures do
      group_being_deleted = create(:group, state: :deletion_in_progress)
      create(:dependency_firewall_monitored_package, project_id: project.id, namespace_id: group_being_deleted.id)
      create(:dependency_firewall_namespace_monitor_stat, namespace_id: group_being_deleted.id, malicious_packages: 7)
      expect(refresh_service).not_to receive(:new)

      described_class.new.perform(group_being_deleted.id)

      expect(stats.find_by!(namespace_id: group_being_deleted.id).malicious_packages).to eq(7)
    end

    it 'does nothing on a Geo secondary site' do
      stub_secondary_site

      expect(refresh_service).not_to receive(:new)

      perform
    end

    it 'lets a failed write on the sec database propagate so Sidekiq retries' do
      allow(stats).to receive(:upsert_counts!).and_raise(ActiveRecord::StatementInvalid, 'boom')

      expect { perform }.to raise_error(ActiveRecord::StatementInvalid, 'boom')
    end
  end
end
