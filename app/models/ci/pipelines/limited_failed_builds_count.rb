# frozen_string_literal: true

module Ci
  module Pipelines
    # Counts the latest failed builds of a pipeline, up to `Ci::Pipeline::COUNT_FAILED_JOBS_LIMIT`.
    # One query loads the counts of all the pipelines in a batch. A LATERAL join applies the limit
    # to each pipeline, which a preloaded association with a `limit` cannot do.
    class LimitedFailedBuildsCount
      def self.load_counts(keys, loader)
        counts_for(keys).each { |id, partition_id, count| loader.call([id, partition_id], count) }
      end

      def initialize(pipeline)
        @pipeline = pipeline
      end

      def value
        BatchLoader.for([pipeline.id, pipeline.partition_id]).batch(default_value: 0) do |keys, loader|
          self.class.load_counts(keys, loader)
        end
      end

      def self.counts_for(keys)
        ::Ci::Pipeline
          .where([:id, :partition_id] => keys)
          .joins("CROSS JOIN LATERAL (#{count_sql(keys.map(&:last).uniq)}) failed_builds")
          .limit(keys.size)
          .pluck(:id, :partition_id, Arel.sql('failed_builds.failed_builds_count'))
      end
      private_class_method :counts_for

      def self.count_sql(partition_ids)
        builds = ::Ci::Build.arel_table
        pipelines = ::Ci::Pipeline.arel_table

        limited_failed_builds = ::Ci::Build
          .latest
          .failed
          .in_partition(partition_ids) # literal IDs let the planner prune the other partitions
          .where(builds[:commit_id].eq(pipelines[:id]))
          .where(builds[:partition_id].eq(pipelines[:partition_id]))
          .limit(::Ci::Pipeline::COUNT_FAILED_JOBS_LIMIT)
          .select(1)

        "SELECT COUNT(*) AS failed_builds_count FROM (#{limited_failed_builds.to_sql}) limited_failed_builds"
      end
      private_class_method :count_sql

      private

      attr_reader :pipeline
    end
  end
end
