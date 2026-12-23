# frozen_string_literal: true

module Repositories
  # Audits changes to an organization's push rule (OrganizationPushRule), edited in the Admin area.
  class OrganizationPushRulesChangesAuditor < BasePushRulesChangesAuditor
    EVENT_TYPE_PER_ATTR = {
      max_file_size: 'organization_push_rules_max_file_size_updated',
      file_name_regex: 'organization_push_rules_file_name_regex_updated',
      author_email_regex: 'organization_push_rules_author_email_regex_updated',
      commit_message_negative_regex: 'organization_push_rules_commit_message_negative_regex_updated',
      commit_message_regex: 'organization_push_rules_commit_message_regex_updated',
      branch_name_regex: 'organization_push_rules_branch_name_regex_updated',
      commit_committer_check: 'organization_push_rules_commit_committer_check_updated',
      reject_unsigned_commits: 'organization_push_rules_reject_unsigned_commits_updated',
      reject_non_dco_commits: 'organization_push_rules_reject_non_dco_commits_updated',
      deny_delete_tag: 'organization_push_rules_reject_deny_delete_tag_updated',
      member_check: 'organization_push_rules_reject_member_check_updated',
      prevent_secrets: 'organization_push_rules_prevent_secrets_updated'
    }.freeze

    def execute
      EVENT_TYPE_PER_ATTR.each do |attr, event_name|
        audit_changes(
          attr,
          as: ::PushRuleable::AUDIT_LOG_ALLOWLIST[attr],
          entity: ::Gitlab::Audit::InstanceScope.new,
          model: model,
          event_type: event_name
        )
      end
    end

    private

    def target_details
      model.organization.name
    end
  end
end
