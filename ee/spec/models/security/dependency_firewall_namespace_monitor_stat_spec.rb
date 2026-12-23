# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewallNamespaceMonitorStat, feature_category: :dependency_firewall do
  let_it_be(:group) { create(:group) }

  describe 'validations' do
    it { is_expected.to validate_presence_of(:namespace_id) }
  end

  describe '.increment!', :clean_gitlab_redis_shared_state do
    def buffered_entries
      described_class.write_buffer.stage!
      described_class.write_buffer.staged_batch(10)
    end

    it 'adds one to the buffer and writes no row', :aggregate_failures do
      expect { described_class.increment!(namespace_id: group.id, category: :license) }
        .not_to change { described_class.count }

      expect(buffered_entries).to contain_exactly(
        have_attributes(
          namespace_id: group.id,
          category: Security::DependencyFirewallMonitoredPackage.categories['license'],
          events_count: 1
        )
      )
    end

    context 'with invalid input' do
      using RSpec::Parameterized::TableSyntax

      where(:arguments, :message) do
        { namespace_id: 11, category: :unknown }     | "'unknown' is not a valid category"
        { namespace_id: '11', category: :malicious } | 'namespace_id must be an integer'
      end

      with_them do
        it 'raises and buffers nothing', :aggregate_failures do
          expect { described_class.increment!(**arguments) }.to raise_error(ArgumentError, message)
          expect(described_class.write_buffer.live_size).to eq(0)
        end
      end
    end
  end

  describe '.upsert_counts!' do
    def upsert_counts
      described_class.upsert_counts!(
        namespace_id: group.id, malicious_packages: 1, vulnerability_packages: 2, license_packages: 0, ledger_rows: 5
      )
    end

    it 'changes only the unique columns and the row count of an existing row' do
      stat = create(:dependency_firewall_namespace_monitor_stat, namespace_id: group.id,
        malicious_events: 3, vulnerability_events: 2, license_events: 1,
        malicious_packages: 4, vulnerability_packages: 5, license_packages: 6, ledger_rows: 20)

      upsert_counts

      expect(stat.reload).to have_attributes(
        malicious_events: 3, vulnerability_events: 2, license_events: 1,
        malicious_packages: 1, vulnerability_packages: 2, license_packages: 0, ledger_rows: 5
      )
    end

    it 'inserts a row with zero events for a new group', :aggregate_failures do
      expect { upsert_counts }.to change { described_class.count }.by(1)

      expect(described_class.find_by!(namespace_id: group.id)).to have_attributes(
        malicious_events: 0, vulnerability_events: 0, license_events: 0,
        malicious_packages: 1, vulnerability_packages: 2, license_packages: 0, ledger_rows: 5
      )
    end
  end

  describe '.each_batch_of_namespace_ids' do
    it 'yields the namespace ids in batches' do
      namespace_ids = Array.new(3) { create(:dependency_firewall_namespace_monitor_stat).namespace_id }.sort

      expect { |block| described_class.each_batch_of_namespace_ids(of: 2, &block) }
        .to yield_successive_args(namespace_ids.first(2), namespace_ids.last(1))
    end
  end

  describe '.delete_for_namespace' do
    it 'deletes the figures row of the group and no other' do
      create(:dependency_firewall_namespace_monitor_stat, namespace_id: group.id)
      other = create(:dependency_firewall_namespace_monitor_stat)

      described_class.delete_for_namespace(group.id)

      expect(described_class.all).to contain_exactly(other)
    end
  end

  context 'with loose foreign keys' do
    context 'when the group is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:group) }
        let_it_be(:model) { create(:dependency_firewall_namespace_monitor_stat, namespace_id: parent.id) }
      end
    end
  end
end
