# frozen_string_literal: true

module Projects
  class UnlinkForkService < BaseService
    # Close existing MRs coming from the project and remove it from the fork network
    def execute(refresh_statistics: true)
      fork_network = @project.fork_network
      forked_from = @project.forked_from_project

      return unless fork_network

      log_info(message: "UnlinkForkService: Unlinking fork network", fork_network_id: fork_network.id)

      ::Projects::CloseForkMergeRequestsService.new(project: @project, current_user: @current_user).execute

      Project.transaction do
        # Get out of the fork network as a member and
        # remove references from all its direct forks.
        @project.fork_network_member.destroy
        @project.forked_to_members.update_all(forked_from_project_id: nil)

        # The project is not necessarily a fork, so update the fork network originating
        # from this project
        fork_network = @project.root_of_fork_network
        fork_network.update(root_project: nil, deleted_root_project_name: @project.full_name) if fork_network

        if Feature.enabled?(:async_object_pool_disconnect, @project)
          @project.schedule_leave_pool_repository
        else
          @project.leave_pool_repository
        end
      end

      ProjectCacheWorker.perform_async(project.id, [], %w[repository_size]) if refresh_statistics

      # When the project getting out of the network is a node with parent
      # and children, both the parent and the node needs a cache refresh.
      [forked_from, @project].compact.each do |project|
        refresh_forks_count(project)
      end
    end

    private

    def refresh_forks_count(project)
      Projects::ForksCountService.new(project).refresh_cache
    end
  end
end

Projects::UnlinkForkService.prepend_mod_with('Projects::UnlinkForkService')
