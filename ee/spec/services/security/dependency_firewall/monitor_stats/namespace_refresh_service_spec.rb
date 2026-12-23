# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::MonitorStats::NamespaceRefreshService, feature_category: :dependency_firewall do
  let_it_be(:group) { create(:group) }
  let_it_be(:project_a) { create(:project, group: group) }
  let_it_be(:project_b) { create(:project, group: group) }

  let(:ledger) { Security::DependencyFirewallMonitoredPackage }
  let(:stats) { Security::DependencyFirewallNamespaceMonitorStat }

  def create_row(project, *traits, **attrs)
    create(:dependency_firewall_monitored_package, *traits, project_id: project.id, namespace_id: group.id, **attrs)
  end

  def stored_figures
    stats.find_by!(namespace_id: group.id).attributes.symbolize_keys.slice(
      :malicious_packages, :vulnerability_packages, :license_packages, :ledger_rows,
      :malicious_events, :vulnerability_events, :license_events
    )
  end

  describe '#execute' do
    subject(:execute) { described_class.new(group).execute }

    it 'counts one identifier in two projects as one package and two rows', :aggregate_failures do
      create_row(project_a, identifier: 'pkg:npm/evil-pkg@1.0.0')
      create_row(project_b, identifier: 'pkg:npm/evil-pkg@1.0.0')

      execute

      expect(stored_figures).to include(malicious_packages: 1, ledger_rows: 2)
    end

    it 'counts each category on its own and sums the rows' do
      create_row(project_a, identifier: 'pkg:npm/evil-pkg@1.0.0')
      create_row(project_a, :vulnerability, identifier: 'pkg:npm/lodash@4.17.20')
      create_row(project_b, :vulnerability, identifier: 'pkg:npm/minimist@1.2.0')
      create_row(project_b, category: :license, identifier: 'pkg:npm/gpl-pkg@2.0.0')

      execute

      expect(stored_figures).to include(
        malicious_packages: 1, vulnerability_packages: 2, license_packages: 1, ledger_rows: 4)
    end

    it 'counts a row last seen 200 days ago' do
      create_row(project_a, first_seen_at: 200.days.ago, last_seen_at: 200.days.ago)

      execute

      expect(stored_figures).to include(malicious_packages: 1, ledger_rows: 1)
    end

    it 'counts no row of another group' do
      create(:dependency_firewall_monitored_package, project_id: project_a.id, namespace_id: create(:group).id)

      execute

      expect(stored_figures).to include(malicious_packages: 0, ledger_rows: 0)
    end

    context 'when the group has a figures row' do
      before do
        create(:dependency_firewall_namespace_monitor_stat, namespace_id: group.id,
          malicious_events: 3, vulnerability_events: 2, license_events: 1,
          malicious_packages: 9, vulnerability_packages: 9, license_packages: 9, ledger_rows: 27)
      end

      it 'lowers the unique figure and the row count after a project loses its rows and keeps the event figures',
        :aggregate_failures do
        create_row(project_a, identifier: 'pkg:npm/evil-pkg@1.0.0')
        create_row(project_b, identifier: 'pkg:npm/other-pkg@1.0.0')
        described_class.new(group).execute

        expect(stored_figures).to include(malicious_packages: 2, ledger_rows: 2)

        ledger.where(project_id: project_b.id).delete_all
        described_class.new(group).execute

        expect(stored_figures).to eq(
          malicious_packages: 1, vulnerability_packages: 0, license_packages: 0, ledger_rows: 1,
          malicious_events: 3, vulnerability_events: 2, license_events: 1)
      end

      it 'stores zero unique figures and a zero row count for an empty ledger' do
        execute

        expect(stored_figures).to eq(
          malicious_packages: 0, vulnerability_packages: 0, license_packages: 0, ledger_rows: 0,
          malicious_events: 3, vulnerability_events: 2, license_events: 1)
      end
    end
  end
end
