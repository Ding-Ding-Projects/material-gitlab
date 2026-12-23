# frozen_string_literal: true

module Gitlab
  module Usage
    module Metrics
      module Instrumentations
        class EpicsDeepestRelationshipLevelMetric < DatabaseMetric
          operation :count

          # @note Overrides value and to_sql because the recursive depth query has no id range to batch over.
          def value
            alt_usage_data(fallback: FALLBACK) do
              relation.maximum(Gitlab::ObjectHierarchy::DEPTH_COLUMN).to_i
            end
          end

          def to_sql
            relation
              .unscope(:select)
              .select(Epic.arel_table[Gitlab::ObjectHierarchy::DEPTH_COLUMN].maximum)
              .to_sql
          end

          def relation
            Gitlab::ObjectHierarchy
              .new(Epic.where(parent_id: nil))
              .base_and_descendants(with_depth: true)
          end
        end
      end
    end
  end
end
