# frozen_string_literal: true

require 'spec_helper'
require File.expand_path('ee/elastic/migrate/20261207120000_backfill_ascp_security_context_in_vulnerabilities.rb')

RSpec.describe BackfillAscpSecurityContextInVulnerabilities, feature_category: :vulnerability_management do
  let(:version) { 20261207120000 }
  let(:migration) { described_class.new(version) }

  before do
    stub_ee_application_setting(elasticsearch_search: true, elasticsearch_indexing: true)
    set_elasticsearch_migration_to(version, including: false)
  end

  def link_to_component(finding, component = create(:security_ascp_component, project: finding.project))
    create(:vulnerability_finding_ascp_component_link, project: finding.project,
      vulnerability_finding: finding, ascp_component: component)
  end

  describe 'migration_options', :elastic do
    it 'has migration options set', :aggregate_failures do
      expect(migration).to be_batched
      expect(migration.throttle_delay).to eq(30.seconds)
      expect(migration.batch_size).to eq(30_000)
    end
  end

  describe '#migrate', :elastic do
    let_it_be(:linked_reads) do
      create_list(:vulnerability_read, 2).each { |read| link_to_component(read.vulnerability_occurrence) }
    end

    let_it_be(:unlinked_read) { create(:vulnerability_read) }
    let_it_be(:link_without_vulnerability) { link_to_component(create(:vulnerabilities_finding)) }

    subject(:migrate) { migration.migrate }

    before do
      migration.set_migration_state(current_id: 0)
    end

    it_behaves_like 'it syncs vulnerabilities with ES', -> { linked_reads.map(&:id) }, :migrate

    it 'resumes after the last processed finding on the next run', :aggregate_failures do
      allow(migration).to receive_messages(batch_size: 1, limit_per_iteration: 1)
      finding_ids = linked_reads.map(&:vulnerability_occurrence_id).sort

      migration.migrate
      expect(migration.migration_state[:current_id]).to eq(finding_ids.first)
      expect(migration).not_to be_completed

      migration.migrate
      expect(migration.migration_state[:current_id]).to eq(finding_ids.last)
      expect(migration).to be_completed
    end

    context 'when dual-write to the vulnerability_reads index is disabled' do
      before do
        stub_feature_flags(vulnerability_read_es_dual_write: false)
        migration.bookkeeping_service.clear_tracking!
      end

      it 'tracks only references for the vulnerabilities index' do
        migration.migrate

        tracked = migration.bookkeeping_service.queued_items.values.flatten(1).map(&:first)
        expect(tracked).to match_array(
          linked_reads.map { |read| Search::Elastic::References::Vulnerability.serialize(read) }
        )
      end
    end

    context 'when linked vulnerabilities belong to projects in subgroups' do
      let_it_be(:subgroup_reads) do
        Array.new(2) do
          project = create(:project, group: create(:group, parent: create(:group)))
          create(:vulnerability_read, project: project).tap { |read| link_to_component(read.vulnerability_occurrence) }
        end
      end

      it 'preloads their root ancestors' do
        tracked = []
        allow(::Elastic::ProcessInitialBookkeepingService).to receive(:track!) { |*reads| tracked.concat(reads) }

        migrate

        expect(tracked).to include(*subgroup_reads)
        expect { tracked.each(&:es_parent) }.not_to exceed_query_limit(0)
      end
    end

    context 'when a linked vulnerability belongs to a deleted project' do
      let_it_be(:orphaned_read) do
        create(:vulnerability_read).tap do |read|
          link_to_component(read.vulnerability_occurrence)
          read.update_column(:project_id, non_existing_record_id)
        end
      end

      it 'skips it and tracks the rest of the batch', :aggregate_failures do
        tracked = []
        allow(::Elastic::ProcessInitialBookkeepingService).to receive(:track!) { |*reads| tracked.concat(reads) }

        expect { migration.migrate }.not_to raise_error

        expect(tracked).to match_array(linked_reads)
        expect(migration).to be_completed
      end
    end
  end

  describe '#completed?', :elastic do
    context 'when there are linked vulnerability reads to process' do
      let_it_be(:linked_read) { create(:vulnerability_read) }

      before_all do
        link_to_component(linked_read.vulnerability_occurrence)
      end

      it 'returns false' do
        expect(migration).not_to be_completed
      end

      context 'when they have all been processed' do
        before do
          migration.set_migration_state(current_id: linked_read.vulnerability_occurrence_id)
        end

        it 'returns true' do
          expect(migration).to be_completed
        end
      end
    end

    context 'when no vulnerability read is linked to a component' do
      let_it_be(:unlinked_read) { create(:vulnerability_read) }
      let_it_be(:link_without_vulnerability) { link_to_component(create(:vulnerabilities_finding)) }

      it 'returns true' do
        expect(migration).to be_completed
      end
    end
  end

  describe 'reindexing a linked vulnerability', :elastic_delete_by_query, :sidekiq_inline do
    let(:vulnerability_read) { create(:vulnerability_read) }
    let(:security_context) do
      {
        'security_boundary' => %w[NETWORK_ACCESS],
        'authentication_model' => 'true',
        'authorization_model' => 'elevated',
        'data_sensitivity' => 'false'
      }
    end

    before do
      allow(Search::Elastic::References::Vulnerabilities::Read)
        .to receive(:backfill_occurrence_id_completed?).and_return(true)

      migration.bookkeeping_service.track!(vulnerability_read)
      ensure_elasticsearch_index!
      migration.set_migration_state(current_id: 0)
    end

    # The link is written after the document was indexed at the latest schema version,
    # so nothing but the link itself says the document is stale.
    it 'populates ascp_security_context in both indexes', :aggregate_failures do
      expect(indexed_document(Vulnerability)).to include(
        'schema_version' => Search::Elastic::References::Vulnerability::SCHEMA_VERSION,
        'ascp_security_context' => nil
      )

      context = create(:security_ascp_security_context, project: vulnerability_read.project, **security_context)
      link_to_component(vulnerability_read.vulnerability_occurrence, context.component)

      migration.migrate
      ensure_elasticsearch_index!

      expect(indexed_document(Vulnerability)['ascp_security_context']).to eq(security_context)
      expect(indexed_document(Vulnerabilities::Read)['ascp_security_context']).to eq(security_context)
      expect(migration).to be_completed
    end

    def indexed_document(type)
      items_in_index(Search::Elastic::Types.const_get(type.name, false).index_name, source: true)
        .find { |doc| doc['vulnerability_id'] == vulnerability_read.vulnerability_id }
    end
  end
end
