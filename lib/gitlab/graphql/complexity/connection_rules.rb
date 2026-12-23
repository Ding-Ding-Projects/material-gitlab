# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # How a connection's page size scales the cost of the connection field and everything
      # selected under it. Each rule returns an increment: the field's cost is multiplied by
      # 1 + increment. `multiplier` is the resolver's `complexity_multiplier`.
      module ConnectionRules
        # The default `Resolvers::BaseResolver.complexity_multiplier`. Its spec checks the two still match.
        DEFAULT_MULTIPLIER = 0.01

        # The current rule, 1 + n * multiplier, in the same order of operations as
        # `Types::BaseField#connection_complexity_multiplier`.
        class Current
          def increment(page_size, multiplier)
            page_size * multiplier
          end
        end

        # 1 + per_item * n, scaled by the resolver's multiplier relative to the default. So a resolver
        # that opts out with 0 still adds nothing, and 0.05 still counts five times the default.
        # A page size below 1, such as `first: 0` or a negative `first`, adds nothing.
        class Linear
          def initialize(per_item)
            @per_item = per_item

            freeze
          end

          def increment(page_size, multiplier)
            return 0.0 if page_size < 1

            (multiplier / DEFAULT_MULTIPLIER) * (@per_item * page_size)
          end
        end

        CURRENT = Current.new.freeze
      end
    end
  end
end
