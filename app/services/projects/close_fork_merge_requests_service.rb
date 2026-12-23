# frozen_string_literal: true

module Projects
  # Closes open cross-project merge requests from and to a project in its fork network, without changing the network.
  class CloseForkMergeRequestsService < BaseProjectService
    def execute
      fork_network = project.fork_network
      return unless fork_network

      fork_network.merge_requests.opened.from_and_to_forks(project).find_each do |merge_request|
        # skip_authorization: the project may already be archived, which would deny the close.
        ::MergeRequests::CloseService.new(
          project: project,
          current_user: current_user,
          params: { skip_authorization: true }
        ).execute(merge_request)

        log_info(message: "CloseForkMergeRequestsService: Closed merge request", merge_request_id: merge_request.id)
      end
    end
  end
end
