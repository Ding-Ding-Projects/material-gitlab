# frozen_string_literal: true

module Analytics
  module AggregationEngines
    module Support
      # Association options shared by engine dimensions.
      module Associations
        # Loads the routes of the project and its parent namespace with the rows,
        # so rendering `webPath` or `fullPath` for each row runs no extra queries.
        PROJECT = {
          finder: ->(ids) { Project.id_in(ids).inc_routes.index_by(&:id) },
          preloader: Preloaders::ProjectPolicyPreloader
        }.freeze
      end
    end
  end
end
