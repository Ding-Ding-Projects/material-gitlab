# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Repositories::OrganizationPushRulesChangesAuditor, feature_category: :source_code_management do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:current_user) { create(:admin) }

  let(:push_rule) { create(:organization_push_rule, organization: organization) }

  subject(:changes_auditor) { described_class.new(current_user, push_rule) }

  before do
    stub_licensed_features(admin_audit_log: true, audit_events: true)
  end

  context 'when auditing changes in organization push rules' do
    using RSpec::Parameterized::TableSyntax

    # rubocop:disable Layout/LineLength -- an aligned parameterized table reads best on one line per case
    where(:key, :old_value, :new_value, :event_name) do
      :commit_committer_check        | false      | true                | 'organization_push_rules_commit_committer_check_updated'
      :commit_committer_check        | true       | false               | 'organization_push_rules_commit_committer_check_updated'
      :reject_unsigned_commits       | false      | true                | 'organization_push_rules_reject_unsigned_commits_updated'
      :reject_unsigned_commits       | true       | false               | 'organization_push_rules_reject_unsigned_commits_updated'
      :reject_non_dco_commits        | false      | true                | 'organization_push_rules_reject_non_dco_commits_updated'
      :reject_non_dco_commits        | true       | false               | 'organization_push_rules_reject_non_dco_commits_updated'
      :deny_delete_tag               | false      | true                | 'organization_push_rules_reject_deny_delete_tag_updated'
      :deny_delete_tag               | true       | false               | 'organization_push_rules_reject_deny_delete_tag_updated'
      :member_check                  | false      | true                | 'organization_push_rules_reject_member_check_updated'
      :member_check                  | true       | false               | 'organization_push_rules_reject_member_check_updated'
      :prevent_secrets               | false      | true                | 'organization_push_rules_prevent_secrets_updated'
      :prevent_secrets               | true       | false               | 'organization_push_rules_prevent_secrets_updated'
      :branch_name_regex             | nil        | "\\Asecurity-.*\\z" | 'organization_push_rules_branch_name_regex_updated'
      :branch_name_regex             | ".*\\w{2}" | "\\Asecurity-.*\\z" | 'organization_push_rules_branch_name_regex_updated'
      :commit_message_regex          | nil        | "\\Asecurity-.*\\z" | 'organization_push_rules_commit_message_regex_updated'
      :commit_message_regex          | ".*\\w{2}" | "\\Asecurity-.*\\z" | 'organization_push_rules_commit_message_regex_updated'
      :commit_message_negative_regex | nil        | "\\Asecurity-.*\\z" | 'organization_push_rules_commit_message_negative_regex_updated'
      :commit_message_negative_regex | ".*\\w{2}" | "\\Asecurity-.*\\z" | 'organization_push_rules_commit_message_negative_regex_updated'
      :author_email_regex            | nil        | "\\Asecurity-.*\\z" | 'organization_push_rules_author_email_regex_updated'
      :author_email_regex            | ".*\\w{2}" | "\\Asecurity-.*\\z" | 'organization_push_rules_author_email_regex_updated'
      :file_name_regex               | nil        | "\\Asecurity-.*\\z" | 'organization_push_rules_file_name_regex_updated'
      :file_name_regex               | ".*\\w{2}" | "\\Asecurity-.*\\z" | 'organization_push_rules_file_name_regex_updated'
      :max_file_size                 | 0          | 132                 | 'organization_push_rules_max_file_size_updated'
      :max_file_size                 | 12         | 42                  | 'organization_push_rules_max_file_size_updated'
    end
    # rubocop:enable Layout/LineLength

    with_them do
      before do
        push_rule.update!(key => old_value)
        push_rule.update!(key => new_value)
      end

      it 'audits the change in push rule correctly', :aggregate_failures do
        expect do
          changes_auditor.execute
        end.to change { AuditEventReader.count }.by(1)

        event = AuditEventReader.last

        expect(event).to be_a(AuditEvents::InstanceAuditEvent)
        expect(event.event_name).to eq(event_name)
        expect(event.author).to eq(current_user)
        expect(event.details[:change]).to eq(::PushRuleable::AUDIT_LOG_ALLOWLIST[key])
        expect(event.details[:from]).to eq(old_value)
        expect(event.details[:to]).to eq(new_value)
        expect(event.target_type).to eq('OrganizationPushRule')
        expect(event.target_id).to eq(push_rule.id)
        expect(event.target_details).to eq(organization.name)
      end

      it 'audits against the instance scope with the event type of the attribute' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: event_name,
            author: current_user,
            scope: an_instance_of(::Gitlab::Audit::InstanceScope),
            target: push_rule
          )
        ).and_call_original

        changes_auditor.execute
      end
    end
  end

  context 'when the push rule has just been created' do
    let(:push_rule) do
      create(
        :organization_push_rule,
        organization: organization,
        reject_unsigned_commits: true,
        commit_message_regex: 'Fixes \d+'
      )
    end

    it 'audits the settings that differ from the defaults', :aggregate_failures do
      expect { changes_auditor.execute }.to change { AuditEventReader.count }.by(2)

      events = AuditEventReader.last(2).index_by(&:event_name)
      toggle_event = events['organization_push_rules_reject_unsigned_commits_updated']
      regex_event = events['organization_push_rules_commit_message_regex_updated']

      expect(toggle_event.details[:from]).to be(false)
      expect(toggle_event.details[:to]).to be(true)
      expect(regex_event.details[:from]).to be_nil
      expect(regex_event.details[:to]).to eq('Fixes \d+')
    end
  end

  context 'when no audited setting has changed' do
    it 'does not audit' do
      expect { changes_auditor.execute }.not_to change { AuditEventReader.count }
    end
  end

  context 'when an empty regex is saved over an unset one' do
    before do
      push_rule.update!(commit_message_regex: '')
    end

    it 'does not audit' do
      expect { changes_auditor.execute }.not_to change { AuditEventReader.count }
    end
  end

  context 'when audit events are not licensed' do
    before do
      stub_licensed_features(admin_audit_log: false, extended_audit_events: false, audit_events: false)
      push_rule.update!(reject_unsigned_commits: true)
    end

    it 'does not audit' do
      expect { changes_auditor.execute }.not_to change { AuditEventReader.count }
    end
  end

  context 'for EVENT_TYPE_PER_ATTR' do
    it 'defines audit event types for all the audit log allowlist attributes for organization push rule changes' do
      expect(described_class::EVENT_TYPE_PER_ATTR.keys).to match_array(::PushRuleable::AUDIT_LOG_ALLOWLIST.keys)
    end
  end
end
