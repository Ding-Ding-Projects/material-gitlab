# frozen_string_literal: true

class ForkProjectsFinder < ProjectsFinder
  def initialize(project, params: {}, current_user: nil)
    super(
      params: params,
      current_user: current_user,
      project_ids_relation: project.forked_to_members.select(:project_id)
    )
  end
end
