# frozen_string_literal: true

module Search
  module Elastic
    module ChangeTrigger
      # Turns one batch of rows that Siphon reports as changed into Advanced Search work for groups. Documents
      # are still built by the bulk indexer from the database; this only decides which ones to rebuild.
      class DrainService
        # Siphon names each stream after its table. A DELETE carries only the primary key, which for these is the
        # namespace ID of the group document they feed.
        NAMESPACE_MODELS = [::Namespace, ::Namespace::Detail, ::NamespaceSetting, ::GroupDeletionSchedule].freeze
        DELETE_TIMEOUT = '1m'
        SUBGROUPS_COMPARED = 1_000
        SUBTREE_IDS_LOOKED_UP = 1_000
        # A message holds up to 1,000 rows, so a batch can name thousands of groups. Each slice bounds the IN lists
        # and the Elasticsearch lookup.
        NAMESPACES_PER_SLICE = 100

        # Set once a lone retry fails, and kept across runs: a new run would otherwise start with a full read.
        # Expires so a forgotten probe can't slow the drain for good.
        PROBING_KEY = 'search:elastic:change_trigger:probing'
        PROBING_TTL = 1.hour

        DeleteFailedError = Class.new(StandardError)
        SearchFailedError = Class.new(StandardError)

        def initialize(queue:, client: ::Gitlab::Search::Client.new)
          @queue = queue
          @client = client
          # Cached from PROBING_KEY on first read; the cron worker reuses this instance for every batch of one run.
          @probing = nil
        end

        # @note The batch is acknowledged only after everything succeeded, so a failure redelivers it.
        def execute
          # After a lone retry fails, the next new message is read alone: if the cluster is the problem rather than
          # the message, only that one joins the failing set before its failure ends the run.
          batch = queue.read(limit: probing? ? 1 : Queue::BATCH_SIZE)
          return ServiceResponse.success(payload: {}) if batch.empty?

          counts = { changes: batch.changes_count, groups: 0, fan_out: 0, deleted: 0 }
          compared_ids = Set.new
          reached_cluster = false
          namespace_ids(batch.rows).each_slice(NAMESPACES_PER_SLICE) do |ids|
            slice_counts, called_cluster = drain_namespaces(ids, compared_ids)
            counts.merge!(slice_counts) { |_name, total, count| total + count }
            reached_cluster ||= called_cluster
          end
          queue.remove(batch)
          # A batch that never called Elasticsearch, such as one with no indexed groups, says nothing about it.
          self.probing = false if reached_cluster && probing?

          ServiceResponse.success(payload: counts)
        rescue StandardError => e
          raise unless batch&.retried

          self.probing = true

          # A message retried alone failed again, likely for a reason of its own. It comes back after the ack wait,
          # so report it and let the run go on; a fresh batch failing still ends the run, as cluster trouble would.
          ::Gitlab::ErrorTracking.track_exception(e, queue.identifiers(batch.messages.first))
          ServiceResponse.success(payload: { failed: 1 })
        end

        private

        attr_reader :queue, :client

        def probing?
          @probing = ::Gitlab::Redis::SharedState.with { |redis| redis.exists?(PROBING_KEY) } if @probing.nil? # rubocop:disable CodeReuse/ActiveRecord -- Redis, not ActiveRecord
          @probing
        end

        def probing=(value)
          ::Gitlab::Redis::SharedState.with do |redis|
            value ? redis.set(PROBING_KEY, 1, ex: PROBING_TTL) : redis.del(PROBING_KEY)
          end
          @probing = value
        end

        # @note Also returns whether Elasticsearch was called, since only a batch that reached it can end probing.
        #   A parent and its indexed subgroup can land in different slices, so groups an earlier slice already
        #   compared are skipped and the subgroup fans out only once.
        def drain_namespaces(namespace_ids, compared_ids)
          changed = ::Group.id_in(namespace_ids).with_route.to_a
          groups = changed.select(&:use_elasticsearch?)
          candidates = (groups + indexed_groups_below(changed - groups)).uniq.reject { |g| compared_ids.include?(g.id) }
          compared_ids.merge(candidates.map(&:id))
          comparing = candidates.any? && ::Elastic::DataMigrationService.migration_has_finished?(:add_active_to_groups)
          fan_out = comparing ? groups_with_changed_active(candidates) : []
          deleted_ids = namespace_ids - ::Namespace.id_in(namespace_ids).pluck_primary_key
          deleting = deleted_ids.any? && ::Elastic::DataMigrationService.migration_has_finished?(:create_groups_index)

          delete_documents(deleted_ids) if deleting
          # Fan out before tracking: once the group is reindexed, a retry can no longer see that active changed.
          ::Search::Elastic::GroupActiveStateWorker.bulk_perform_async_with_contexts(
            fan_out, arguments_proc: ->(group) { group.id }, context_proc: ->(group) { { namespace: group } }
          )
          ::Elastic::ProcessBookkeepingService.track!(*groups) if groups.any?

          [{ groups: groups.size, fan_out: fan_out.size, deleted: deleted_ids.size }, comparing || deleting]
        end

        # @note Renaming a group rewrites its descendants' routes in bulk, so routes rows matter even though
        #   the namespaces rows don't change. A routes DELETE carries only its ID and needs nothing: the
        #   namespace's own DELETE removes the document.
        def namespace_ids(rows)
          ids = NAMESPACE_MODELS.flat_map do |model|
            rows.fetch(model.table_name, []).map { |row| row[model.primary_key] }
          end
          ids += rows.fetch('routes', []).filter_map { |row| row['source_id'] if row['source_type'] == 'Namespace' }
          ids.compact.map(&:to_i).uniq
        end

        # @note `active` depends on every ancestor, so when a group's own value changes its descendants'
        #   documents go stale too. Siphon sends no old values, so the indexed value is the old one. Direct
        #   subgroups are compared too: a callback may have reindexed only the group before this runs.
        def groups_with_changed_active(groups)
          subgroups = ::Group.by_parent(groups.map(&:id)).limit(SUBGROUPS_COMPARED).to_a
          ids = (groups + subgroups).map(&:id).uniq
          stale = stale_active_ids(ids)
          parents_of_stale = subgroups.filter_map { |subgroup| subgroup.parent_id if stale.include?(subgroup.id) }

          groups.select { |group| stale.include?(group.id) || parents_of_stale.include?(group.id) }
        end

        def stale_active_ids(ids)
          active_ids = ::Group.id_in(ids).self_and_ancestors_active.pluck_primary_key.to_set
          indexed = indexed_active(ids)

          ids.select { |id| indexed.key?(id) && indexed[id] != active_ids.include?(id) }.to_set
        end

        # @note Under limited indexing a subgroup can be indexed while its parent is not, and the parent's change
        #   still makes its `active` stale. The subtree's IDs are loaded first (as a subquery the planner hashes
        #   every indexed namespace), then looked up in slices to keep each `IN` list small.
        def indexed_groups_below(groups)
          return [] if groups.empty? || !::Gitlab::CurrentSettings.elasticsearch_limit_indexing?

          self_and_descendant_group_ids(groups.map(&:id)).each_slice(SUBTREE_IDS_LOOKED_UP).flat_map do |ids|
            ::Group.id_in(::ElasticsearchIndexedNamespace.primary_key_in(ids).select(:namespace_id)).to_a
          end
        end

        # @note Large hierarchies have their descendant IDs cached in namespace_descendants; the rest are walked.
        def self_and_descendant_group_ids(ids)
          cached = ::Namespaces::Descendants.up_to_date_self_and_descendant_group_ids(ids)
          uncached = ids - cached.keys
          walked = uncached.any? ? ::Group.id_in(uncached).self_and_descendant_ids.map(&:id) : []

          (cached.values.flatten + walked).uniq
        end

        def indexed_active(ids)
          response = client.search(index: References::Group.index, body: {
            size: ids.size, _source: ['active'], query: { ids: { values: ids.map(&:to_s) } }
          })

          # Partial results don't raise, and a group on a failed shard would look not indexed and skip its fan-out.
          if response.dig('_shards', 'failed').to_i > 0
            raise SearchFailedError, "Looking up indexed groups failed: #{response['_shards']}"
          end

          response['hits']['hits'].each_with_object({}) do |hit, indexed|
            next unless hit['_source'].key?('active')

            indexed[hit['_id'].to_i] = hit['_source']['active']
          end
        end

        # @note The routing went with the row, so this deletes by ID on every shard. IDs of other namespace
        #   types match nothing, because namespace IDs are unique across types.
        def delete_documents(ids)
          response = client.delete_by_query(
            index: References::Group.index,
            body: { query: { ids: { values: ids.map(&:to_s) } } },
            conflicts: 'proceed',
            timeout: DELETE_TIMEOUT
          )

          # A timeout or shard failure doesn't raise, so raise here to keep the batch for the next run.
          return unless response['timed_out'] || response['failures'].present?

          raise DeleteFailedError, "Deleting group documents failed: #{response.slice('timed_out', 'failures')}"
        end
      end
    end
  end
end
