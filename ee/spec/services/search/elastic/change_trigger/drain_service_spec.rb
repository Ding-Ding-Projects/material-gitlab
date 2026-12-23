# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Elastic::ChangeTrigger::DrainService, :clean_gitlab_redis_shared_state,
  feature_category: :global_search do
  include_context 'with a Siphon change stream'

  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user_namespace) { create(:user_namespace) }

  let(:client) { instance_double(Gitlab::Search::Client, delete_by_query: { 'timed_out' => false, 'failures' => [] }) }
  let(:queue) { Search::Elastic::ChangeTrigger::Queue.new(change_subscription) }
  let(:tracked) { [] }

  subject(:execute) { described_class.new(queue: queue, client: client).execute.payload }

  before do
    stub_ee_application_setting(elasticsearch_indexing: true)
    allow(Elastic::DataMigrationService).to receive(:migration_has_finished?).and_call_original
    allow(Elastic::DataMigrationService).to receive(:migration_has_finished?)
      .with(:add_active_to_groups).and_return(true)
    allow(Elastic::DataMigrationService).to receive(:migration_has_finished?)
      .with(:create_groups_index).and_return(true)
    allow(client).to receive(:search) { |args| indexed_hits(args, active: true) }
    allow(Elastic::ProcessBookkeepingService).to receive(:track!) { |*records| tracked.concat(records) }
    allow(Search::Elastic::GroupActiveStateWorker).to receive(:bulk_perform_async_with_contexts)
  end

  def indexed_hits(args, active:)
    ids = args.dig(:body, :query, :ids, :values)
    { 'hits' => { 'hits' => ids.map { |id| { '_id' => id, '_source' => { 'active' => active } } } } }
  end

  describe '#execute' do
    it 'returns nothing when no changes are queued' do
      expect(execute).to eq({})
      expect(Elastic::ProcessBookkeepingService).not_to have_received(:track!)
    end

    it 'raises when the stream cannot be read' do
      allow(change_subscription).to receive(:fetch).and_raise(NATS::IO::ConnectionClosedError)

      expect { execute }.to raise_error(NATS::IO::ConnectionClosedError)
    end

    it 'tracks the groups each stream feeds and removes the batch' do
      publish_changes(
        { stream: 'namespaces', row: { id: group.id } },
        { stream: 'namespace_details', row: { namespace_id: subgroup.id } },
        { stream: 'namespace_settings', row: { namespace_id: group.id } },
        { stream: 'group_deletion_schedules', row: { group_id: subgroup.id } },
        { stream: 'routes', row: { id: 1, source_id: subgroup.id, source_type: 'Namespace' } }
      )

      expect(execute).to eq(changes: 5, groups: 2, fan_out: 0, deleted: 0)
      expect(tracked).to match_array([group, subgroup])
      expect(pending_changes).to eq(0)
    end

    it 'tracks a group once when its row changed several times in the batch' do
      3.times { publish_changes({ stream: 'namespaces', row: { id: group.id } }) }

      expect(execute).to include(changes: 3, groups: 1)
      expect(tracked).to eq([group])
      expect(pending_changes).to eq(0)
    end

    it 'drains a package in slices of namespaces and removes it once every slice is done' do
      stub_const("#{described_class}::NAMESPACES_PER_SLICE", 1)
      publish_package(
        { stream: 'namespaces', row: { id: group.id } },
        { stream: 'namespaces', row: { id: subgroup.id } }
      )

      expect(execute).to eq(changes: 2, groups: 2, fan_out: 0, deleted: 0)
      expect(Elastic::ProcessBookkeepingService).to have_received(:track!).with(group)
      expect(Elastic::ProcessBookkeepingService).to have_received(:track!).with(subgroup)
      expect(pending_changes).to eq(0)
    end

    it 'ignores routes of projects, deleted routes and namespaces that are not groups' do
      publish_changes(
        { stream: 'routes', row: { id: 1, source_id: project.id, source_type: 'Project' } },
        { stream: 'routes', row: { id: 2 } },
        { stream: 'namespaces', row: { id: user_namespace.id } }
      )

      expect(execute).to include(changes: 3, groups: 0, deleted: 0)
      expect(Elastic::ProcessBookkeepingService).not_to have_received(:track!)
    end

    context 'with limited indexing' do
      before do
        stub_ee_application_setting(elasticsearch_limit_indexing: true)
        create(:elasticsearch_indexed_namespace, namespace: group)
      end

      it 'tracks only indexed groups' do
        publish_changes(
          { stream: 'namespaces', row: { id: group.id } },
          { stream: 'namespaces', row: { id: user_namespace.id } }
        )

        expect(execute).to include(groups: 1)
        expect(tracked).to eq([group])
      end
    end

    context 'when a group that is not indexed is archived, under limited indexing' do
      before do
        stub_ee_application_setting(elasticsearch_limit_indexing: true)
        create(:elasticsearch_indexed_namespace, namespace: subgroup)
        allow(client).to receive(:search) { |args| indexed_hits(args, active: false) }
        publish_changes({ stream: 'namespace_settings', row: { namespace_id: group.id } })
      end

      it 'fans out from the indexed subgroup when its indexed active value differs' do
        expect(execute).to include(groups: 0, fan_out: 1)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with([subgroup], arguments_proc: kind_of(Proc), context_proc: kind_of(Proc))
      end

      it 'fans out from the indexed subgroup once when it changed in the same batch' do
        publish_changes({ stream: 'namespaces', row: { id: subgroup.id } })

        expect(execute).to include(groups: 1, fan_out: 1)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with([subgroup], arguments_proc: kind_of(Proc), context_proc: kind_of(Proc))
      end

      it 'fans out from the indexed subgroup once when it and its parent are drained in different slices' do
        stub_const("#{described_class}::NAMESPACES_PER_SLICE", 1)
        publish_changes({ stream: 'namespaces', row: { id: subgroup.id } })

        expect(execute).to include(groups: 1, fan_out: 1)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with([subgroup], arguments_proc: kind_of(Proc), context_proc: kind_of(Proc)).once
      end

      it 'does not fan out when the indexed value already matches' do
        allow(client).to receive(:search) { |args| indexed_hits(args, active: true) }

        expect(execute).to include(fan_out: 0)
      end

      it 'looks up the subtree IDs in the indexed namespaces instead of joining the subtree' do
        lookups = ActiveRecord::QueryRecorder.new { execute }.log
          .grep(/"namespaces"."id" IN \(SELECT "elasticsearch_indexed_namespaces"/)

        expect(lookups.size).to eq(1)
        expect(lookups.grep(/descendants_base_cte/)).to be_empty
      end

      it 'reads the subtree IDs from an up-to-date descendants cache' do
        create(:namespace_descendants, namespace: group)

        walks = ActiveRecord::QueryRecorder.new { expect(execute).to include(fan_out: 1) }.log
          .grep(/next_traversal_ids_sibling/)

        expect(walks).to be_empty
      end

      it 'walks the subtree when the descendants cache is outdated' do
        create(:namespace_descendants, namespace: group, outdated_at: 1.hour.ago)

        walks = ActiveRecord::QueryRecorder.new { expect(execute).to include(fan_out: 1) }.log
          .grep(/next_traversal_ids_sibling/)

        expect(walks).not_to be_empty
      end

      it 'looks up the subtree IDs in slices' do
        stub_const("#{described_class}::SUBTREE_IDS_LOOKED_UP", 1)
        nested = create(:group, parent: subgroup)
        create(:elasticsearch_indexed_namespace, namespace: nested)

        lookups = ActiveRecord::QueryRecorder.new { expect(execute).to include(fan_out: 2) }.log
          .grep(/"namespaces"."id" IN \(SELECT "elasticsearch_indexed_namespaces"/)

        expect(lookups.size).to eq(3)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with(contain_exactly(subgroup, nested), arguments_proc: kind_of(Proc), context_proc: kind_of(Proc))
      end
    end

    describe 'deletes' do
      using RSpec::Parameterized::TableSyntax

      before do
        publish_changes({ stream: 'namespaces', row: { id: non_existing_record_id } })
      end

      it 'deletes the documents of namespaces that no longer exist' do
        expect(execute).to include(deleted: 1)
        expect(client).to have_received(:delete_by_query).with(
          index: Search::Elastic::References::Group.index,
          body: { query: { ids: { values: [non_existing_record_id.to_s] } } },
          conflicts: 'proceed',
          timeout: described_class::DELETE_TIMEOUT
        )
      end

      it 'skips the delete while the groups index does not exist' do
        allow(Elastic::DataMigrationService).to receive(:migration_has_finished?)
          .with(:create_groups_index).and_return(false)

        execute

        expect(client).not_to have_received(:delete_by_query)
        expect(pending_changes).to eq(0)
      end

      it 'keeps the batch when Elasticsearch fails, so the next run retries it' do
        allow(client).to receive(:delete_by_query).and_raise(Faraday::ConnectionFailed, 'down')

        expect { execute }.to raise_error(Faraday::ConnectionFailed)
        expect(pending_changes).to eq(1)
      end

      it 'reports a message that fails again when retried alone, and keeps it for the next run' do
        error = Faraday::ConnectionFailed.new('down')
        allow(client).to receive(:delete_by_query).and_raise(error)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
        expect { execute }.to raise_error(Faraday::ConnectionFailed)
        pass_ack_wait

        expect(execute).to eq(failed: 1)
        expect(Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(error, stream_sequence: 1, num_delivered: 2)
        expect(pending_changes).to eq(1)
      end

      it 'reads new changes alone after a lone retry fails, across runs, until a batch reaches Elasticsearch' do
        allow(client).to receive(:delete_by_query).and_raise(Faraday::ConnectionFailed, 'down')
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
        expect { execute }.to raise_error(Faraday::ConnectionFailed)
        pass_ack_wait
        namespaces = [user_namespace, group, subgroup, project.project_namespace]
        publish_changes(*namespaces.map { |namespace| { stream: 'namespaces', row: { id: namespace.id } } })

        expect(described_class.new(queue: queue, client: client).execute.payload).to eq(failed: 1)

        next_run = described_class.new(queue: queue, client: client)
        expect(next_run.execute.payload).to include(changes: 1)
        expect(next_run.execute.payload).to include(changes: 1)
        expect(next_run.execute.payload).to include(changes: 2)
      end

      where(:timed_out, :failures) do
        true  | []
        false | [{ 'shard' => 0 }]
      end

      with_them do
        it 'keeps the batch when the delete times out or has shard failures' do
          allow(client).to receive(:delete_by_query).and_return({ 'timed_out' => timed_out, 'failures' => failures })

          expect { execute }.to raise_error(described_class::DeleteFailedError)
          expect(pending_changes).to eq(1)
        end
      end
    end

    context 'when a group is archived or restored' do
      before do
        publish_changes({ stream: 'namespace_settings', row: { namespace_id: group.id } })
      end

      it 'fans out to descendants before tracking, when the indexed active value differs' do
        allow(client).to receive(:search) { |args| indexed_hits(args, active: false) }

        expect(execute).to include(fan_out: 1)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with([group], arguments_proc: kind_of(Proc), context_proc: kind_of(Proc)).ordered
        expect(Elastic::ProcessBookkeepingService).to have_received(:track!).ordered
        expect(client).to have_received(:search).with(
          index: Search::Elastic::References::Group.index,
          body: { size: 2, _source: ['active'], query: { ids: { values: [group.id.to_s, subgroup.id.to_s] } } }
        )
      end

      it 'schedules the fan-out with the group ID, in the group context' do
        allow(client).to receive(:search) { |args| indexed_hits(args, active: false) }
        allow(Search::Elastic::GroupActiveStateWorker).to receive(:bulk_perform_async_with_contexts).and_call_original

        execute

        jobs = Search::Elastic::GroupActiveStateWorker.jobs
        expect(jobs.pluck('args')).to eq([[group.id]])
        expect(jobs.pluck('meta.root_namespace')).to eq([group.full_path])
      end

      it 'fans out when only a direct subgroup differs, because a callback reindexed the group first' do
        allow(client).to receive(:search) do |args|
          ids = args.dig(:body, :query, :ids, :values)
          hits = ids.map { |id| { '_id' => id, '_source' => { 'active' => id != subgroup.id.to_s } } }
          { 'hits' => { 'hits' => hits } }
        end

        expect(execute).to include(fan_out: 1)
        expect(Search::Elastic::GroupActiveStateWorker).to have_received(:bulk_perform_async_with_contexts)
          .with([group], arguments_proc: kind_of(Proc), context_proc: kind_of(Proc))
      end

      it 'does not fan out when the indexed value already matches' do
        expect(execute).to include(fan_out: 0)
      end

      it 'keeps the batch when the lookup has shard failures, so the next run retries it' do
        allow(client).to receive(:search).and_return(
          { '_shards' => { 'total' => 2, 'failed' => 1 }, 'hits' => { 'hits' => [] } }
        )

        expect { execute }.to raise_error(described_class::SearchFailedError)
        expect(pending_changes).to eq(1)
      end

      it 'does not fan out for a group that is not indexed yet' do
        allow(client).to receive(:search).and_return({ 'hits' => { 'hits' => [] } })

        expect(execute).to include(fan_out: 0)
      end

      it 'does not fan out for a document indexed before active was added' do
        allow(client).to receive(:search)
          .and_return({ 'hits' => { 'hits' => [{ '_id' => group.id.to_s, '_source' => {} }] } })

        expect(execute).to include(fan_out: 0)
      end

      it 'does not compare before the active field is in the mapping' do
        allow(Elastic::DataMigrationService).to receive(:migration_has_finished?)
          .with(:add_active_to_groups).and_return(false)

        expect(execute).to include(fan_out: 0)
        expect(client).not_to have_received(:search)
      end
    end
  end
end
