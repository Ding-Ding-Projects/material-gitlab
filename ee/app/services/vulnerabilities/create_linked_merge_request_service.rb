# frozen_string_literal: true

module Vulnerabilities
  class CreateLinkedMergeRequestService
    def initialize(vulnerability, current_user:, target_branch: nil)
      @vulnerability = vulnerability
      @current_user = current_user
      @target_branch = target_branch
    end

    def execute
      raise Gitlab::Access::AccessDeniedError unless link_service(nil).authorized?

      mr_result = MergeRequests::CreateFromVulnerabilityDataService
        .new(project, vulnerability, current_user, target_branch: target_branch)
        .execute

      unless mr_result[:status] == :success
        return ServiceResponse.error(message: mr_result[:message], reason: :merge_request)
      end

      merge_request = mr_result[:merge_request]
      link_result = link_service(merge_request).execute

      if link_result.error?
        rollback_merge_request(merge_request)

        return ServiceResponse.error(message: link_result.message, reason: :merge_request_link)
      end

      ServiceResponse.success(payload: { merge_request: merge_request })
    end

    private

    attr_reader :vulnerability, :current_user, :target_branch

    def project
      vulnerability.project
    end

    def link_service(merge_request)
      VulnerabilityMergeRequestLinks::CreateService
        .new(project: project, current_user: current_user,
          params: { vulnerability: vulnerability, merge_request: merge_request })
    end

    def rollback_merge_request(merge_request)
      # Gitaly RPCs cannot run inside a transaction, so the MR and its branch are removed by hand.
      merge_request.destroy &&
        ::Branches::DeleteService.new(project, current_user).execute(merge_request.source_branch)
    end
  end
end
