# frozen_string_literal: true

module Users
  class ProjectVisit < ApplicationRecord
    include Users::Visitable
    include PartitionedTable

    self.table_name = "projects_visits"
    self.primary_key = :id

    partitioned_by :visited_at, strategy: :monthly, retain_for: 3.months

    validates :entity_id, presence: true
    validates :user_id, presence: true
    validates :visited_at, presence: true

    MAX_FRECENT_ITEMS = 5
    FRECENT_CANDIDATES = 20

    def self.frecent_projects(user_id:)
      ids = frecent_visits_scores(user_id: user_id, limit: FRECENT_CANDIDATES).pluck("entity_id")
      projects = ::Gitlab::Organizations::Isolation.allow_query_scoping { Project.id_in(ids).index_by(&:id) }

      ids.filter_map { |id| projects[id] }.first(MAX_FRECENT_ITEMS)
    end
  end
end
