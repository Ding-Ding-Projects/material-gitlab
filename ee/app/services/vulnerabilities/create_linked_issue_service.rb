# frozen_string_literal: true

module Vulnerabilities
  class CreateLinkedIssueService
    def initialize(vulnerability, current_user:)
      @vulnerability = vulnerability
      @current_user = current_user
    end

    def execute
      raise Gitlab::Access::AccessDeniedError unless link_service(nil).authorized?

      issue_result = Issues::CreateFromVulnerabilityService
        .new(vulnerability.project, current_user, vulnerability: vulnerability)
        .execute

      return ServiceResponse.error(message: issue_result[:message], reason: :issue) if issue_result[:status] == :error

      issue = issue_result[:issue]
      link_result = link_service(issue).execute

      if link_result.error?
        issue.destroy!

        return ServiceResponse.error(message: link_result.message, reason: :issue_link)
      end

      ServiceResponse.success(payload: { issue: issue })
    end

    private

    attr_reader :vulnerability, :current_user

    def link_service(issue)
      VulnerabilityIssueLinks::CreateService
        .new(current_user, vulnerability, issue, link_type: Vulnerabilities::IssueLink.link_types[:created])
    end
  end
end
