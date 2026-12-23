# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Automatic approval policy bypass for bot-authored merge requests', :sidekiq_inline,
  feature_category: :security_policy_management do
  include GraphqlHelpers
  include ProjectForksHelper
  include RepoHelpers

  let_it_be_with_reload(:project) { create(:project, :repository) }
  let_it_be(:policy_management_project) { create(:project, :repository, namespace: project.namespace) }
  let_it_be(:service_account) { create(:user, :service_account, developer_of: project) }
  let_it_be(:other_service_account) { create(:user, :service_account, developer_of: project) }
  let_it_be(:human) { create(:user, developer_of: project) }
  let_it_be(:project_bot) { create(:user, :project_bot, developer_of: project) }
  let_it_be(:project_bot_token) { create(:personal_access_token, user: project_bot, scopes: %w[api]) }

  # Approval policy branch rules only apply to protected branches
  let_it_be(:protected_branch) { create(:protected_branch, project: project, name: project.default_branch) }

  # Created up front, as in production: creating it inside an inline policy sync job exceeds the query limit
  let_it_be(:security_bot) { ::Users::Internal.in_organization(project.organization).security_bot }

  let(:policy_name) { 'Bot bypass policy' }
  let(:bypass_settings) { { service_accounts: [{ id: service_account.id }] } }
  let(:policies) { [approval_policy(policy_name, bypass_settings)] }
  let(:policy_configuration) do
    create(:security_orchestration_policy_configuration,
      security_policy_management_project: policy_management_project, project: project)
  end

  # SHAs of commits that carry a verified signature by their committer
  let(:signed_shas) { Set.new }

  before do
    stub_licensed_features(security_orchestration_policies: true, multiple_approval_rules: true,
      report_approver_rules: true)

    # Test Gitaly cannot sign commits, and commits are loaded from Gitaly as new instances.
    # verified_system is how GitLab-signed web and API commits are verified: the signer is the
    # owner of the committer email.
    allow(Commit).to receive(:new).and_wrap_original do |original, *args|
      original.call(*args).tap do |commit|
        allow(commit).to receive(:signature) do
          next unless signed_shas.include?(commit.sha)

          build(:ssh_signature, project: project, commit_sha: commit.sha, key: nil, user: nil,
            verification_status: :verified_system)
        end
      end
    end

    sync_policies(policies)
  end

  def approval_policy(name, bypass_settings)
    build(:approval_policy, :any_merge_request,
      name: name,
      branches: [project.default_branch],
      commits: 'any',
      actions: [{ type: 'require_approval', approvals_required: 1, role_approvers: %w[developer maintainer owner] }],
      approval_settings: { prevent_approval_by_author: true, prevent_approval_by_commit_author: true },
      bypass_settings: bypass_settings)
  end

  def sync_policies(policies, force_resync: true)
    policy_yaml = build(:orchestration_policy_yaml, scan_execution_policy: [], approval_policy: policies)
    params = force_resync ? { 'sync_reason' => 'force_resync' } : {}

    create_and_delete_files(policy_management_project, { '.gitlab/security-policies/policy.yml' => policy_yaml }) do
      Security::SyncScanPoliciesWorker.new.perform(policy_configuration.id, params)
    end
  end

  def commit_as(user, branch_name, signed: true, source_project: project, **options)
    sha = source_project.repository.create_file(user, "file-#{SecureRandom.hex(4)}.txt", 'content',
      message: 'Add file', branch_name: branch_name, **options)
    signed_shas << sha if signed
    sha
  end

  # @note Each merge request gets its own source branch so pushes in one example don't leak into others
  def create_merge_request_as(user, signed: true, source_project: project)
    source_branch = "bot-change-#{SecureRandom.hex(4)}"
    source_project.repository.add_branch(user, source_branch, project.default_branch)
    commit_as(user, source_branch, signed: signed, source_project: source_project)

    post api("/projects/#{source_project.id}/merge_requests", user), params: {
      source_branch: source_branch, target_branch: project.default_branch, target_project_id: project.id,
      title: 'Bot change'
    }

    expect(response).to have_gitlab_http_status(:created)

    project.merge_requests.find_by!(iid: json_response['iid'])
  end

  # @note A forced push replaces the source branch with a single commit on the target branch
  def push_commit_as(user, merge_request, signed: true, pusher: user, force: false)
    source_project = merge_request.source_project
    oldrev = merge_request.diff_head_sha
    options = force ? { start_branch_name: project.default_branch, force: true } : {}
    newrev = commit_as(user, merge_request.source_branch, signed: signed, source_project: source_project, **options)

    MergeRequests::RefreshService.new(project: source_project, current_user: pusher)
      .execute(oldrev, newrev, "refs/heads/#{merge_request.source_branch}")

    # A push resets merge_status to unchecked; the frontend would trigger this recheck
    merge_request.reload.check_mergeability
  end

  def update_merge_request_as(user, merge_request, params)
    put api("/projects/#{project.id}/merge_requests/#{merge_request.iid}", user), params: params

    expect(response).to have_gitlab_http_status(:ok)
  end

  def merge_request_state(merge_request)
    query = graphql_query_for(:project, { full_path: project.full_path },
      query_graphql_field(:merge_request, { iid: merge_request.iid.to_s }, <<~FIELDS))
        detailedMergeStatus
        policyBypassStatuses { name bypassed automaticallyBypassed }
      FIELDS

    post_graphql(query, current_user: human)

    graphql_data_at(:project, :merge_request)
  end

  def bypassed_policy_names(merge_request)
    merge_request_state(merge_request)['policyBypassStatuses'].select { |s| s['bypassed'] }.pluck('name')
  end

  def expect_blocked_by_policy(merge_request)
    expect(merge_request_state(merge_request)).to include(
      'detailedMergeStatus' => 'SECURITY_POLICIES_VIOLATIONS',
      'policyBypassStatuses' => [{ 'name' => policy_name, 'bypassed' => false, 'automaticallyBypassed' => false }]
    )
  end

  def spy_on_audits
    allow(Gitlab::Audit::Auditor).to receive(:audit).and_call_original
  end

  def expect_revert_audited(author)
    expect(Gitlab::Audit::Auditor).to have_received(:audit)
      .with(hash_including(name: 'security_policy_merge_request_automatic_bypass_reverted', author: author))
  end

  shared_examples 'automatically bypasses the policy' do
    it 'bypasses the policy without a bypass API call', :aggregate_failures do
      merge_request = create_merge_request_as(author)

      expect(merge_request_state(merge_request)).to include(
        'detailedMergeStatus' => 'MERGEABLE',
        'policyBypassStatuses' => [{ 'name' => policy_name, 'bypassed' => true, 'automaticallyBypassed' => true }]
      )

      expect(merge_request.reload.approval_policy_merge_request_bypass_events).to contain_exactly(
        have_attributes(user_id: author.id, reason: be_present,
          merge_request_diff_id: merge_request.latest_merge_request_diff_id)
      )
    end

    it 'records a bypass audit event' do
      spy_on_audits

      create_merge_request_as(author)

      expect(Gitlab::Audit::Auditor).to have_received(:audit)
        .with(hash_including(name: 'security_policy_merge_request_automatic_bypass', author: author))
    end
  end

  shared_examples 'does not bypass the policy' do
    it 'leaves the merge request blocked by the policy', :aggregate_failures do
      merge_request = create_merge_request_as(author)

      expect_blocked_by_policy(merge_request)
      expect(merge_request.reload.approval_policy_merge_request_bypass_events).to be_empty
    end
  end

  context 'when the author is a service account listed in bypass_settings' do
    let(:author) { service_account }

    it_behaves_like 'automatically bypasses the policy'

    context 'when the merge_request_approval_policy_auto_bypass feature flag is disabled' do
      before do
        stub_feature_flags(merge_request_approval_policy_auto_bypass: false)
      end

      it_behaves_like 'does not bypass the policy'
    end

    context 'when its commits are not signed' do
      it 'leaves the merge request blocked by the policy' do
        merge_request = create_merge_request_as(author, signed: false)

        expect_blocked_by_policy(merge_request)
      end
    end
  end

  context 'when the author is a project bot whose token is listed in bypass_settings' do
    let(:author) { project_bot }
    let(:bypass_settings) { { access_tokens: [{ id: project_bot_token.id }] } }

    it_behaves_like 'automatically bypasses the policy'
  end

  context 'when the author is not an allowed bot' do
    context 'with a service account that is not listed' do
      let(:author) { other_service_account }

      it_behaves_like 'does not bypass the policy'
    end

    context 'with a project bot whose listed token is revoked' do
      let_it_be(:revoked_token) { create(:personal_access_token, :revoked, user: project_bot) }

      let(:author) { project_bot }
      let(:bypass_settings) { { access_tokens: [{ id: revoked_token.id }] } }

      it_behaves_like 'does not bypass the policy'
    end

    context 'with a human not listed in bypass_settings' do
      let(:author) { human }

      it_behaves_like 'does not bypass the policy'
    end

    # Humans in bypass_settings must still bypass explicitly with a reason
    context 'with a human listed in bypass_settings' do
      let(:author) { human }
      let(:bypass_settings) { { users: [{ id: human.id }] } }

      it_behaves_like 'does not bypass the policy'
    end
  end

  context 'when another policy that does not list the bot also applies' do
    let(:other_policy_name) { 'Policy for another bot' }
    let(:policies) do
      [
        approval_policy(policy_name, bypass_settings),
        approval_policy(other_policy_name, { service_accounts: [{ id: other_service_account.id }] })
      ]
    end

    before do
      # SyncAnyMergeRequestApprovalRulesWorker runs inline and exceeds the default limit with two policies
      allow(Gitlab::QueryLimiting::Transaction).to receive(:threshold).and_return(200)
    end

    it 'bypasses only the policy that lists the bot', :aggregate_failures do
      merge_request = create_merge_request_as(service_account)
      state = merge_request_state(merge_request)

      expect(state['detailedMergeStatus']).to eq('SECURITY_POLICIES_VIOLATIONS')
      expect(state['policyBypassStatuses']).to contain_exactly(
        { 'name' => policy_name, 'bypassed' => true, 'automaticallyBypassed' => true },
        { 'name' => other_policy_name, 'bypassed' => false, 'automaticallyBypassed' => false }
      )
    end
  end

  context 'when commits are pushed after the merge request was automatically bypassed' do
    it 'keeps the bypass without an audit event when the bot pushes', :aggregate_failures do
      merge_request = create_merge_request_as(service_account)
      spy_on_audits

      push_commit_as(service_account, merge_request)

      expect(bypassed_policy_names(merge_request)).to contain_exactly(policy_name)
      expect(merge_request.reload.approval_policy_merge_request_bypass_events).to contain_exactly(
        have_attributes(merge_request_diff_id: merge_request.latest_merge_request_diff_id)
      )
      expect(Gitlab::Audit::Auditor).not_to have_received(:audit).with(hash_including(
        name: a_string_starting_with('security_policy_merge_request_automatic_bypass')
      ))
    end

    it 'reverts the bypass when someone else pushes', :aggregate_failures do
      merge_request = create_merge_request_as(service_account)
      spy_on_audits

      push_commit_as(human, merge_request, signed: false)

      expect_blocked_by_policy(merge_request)
      expect(merge_request.reload.approval_policy_merge_request_bypass_events).to be_empty
      expect_revert_audited(human)
    end

    it 'records the signer of the commit as the cause of the revert' do
      merge_request = create_merge_request_as(service_account)
      spy_on_audits

      push_commit_as(human, merge_request, pusher: service_account)

      expect_revert_audited(human)
    end

    it 'does not restore the bypass when the bot pushes after someone else' do
      merge_request = create_merge_request_as(service_account)

      push_commit_as(human, merge_request, signed: false)
      push_commit_as(service_account, merge_request)

      expect(bypassed_policy_names(merge_request)).to be_empty
    end
  end

  context 'when a force-push replaces commits the bot did not sign' do
    it 'bypasses the policy once every commit is signed by the bot', :aggregate_failures do
      merge_request = create_merge_request_as(service_account, signed: false)
      expect(bypassed_policy_names(merge_request)).to be_empty

      push_commit_as(service_account, merge_request, force: true)

      expect(merge_request.reload.commits(load_from_gitaly: true).size).to eq(1)
      expect(bypassed_policy_names(merge_request)).to contain_exactly(policy_name)
    end
  end

  context 'when the target branch is force-pushed' do
    it 'keeps the bypass for the reloaded diff', :aggregate_failures do
      merge_request = create_merge_request_as(service_account)
      old_diff_id = merge_request.latest_merge_request_diff_id

      MergeRequests::RefreshService.new(project: project, current_user: human)
        .execute(project.commit('feature').sha, project.commit.sha, "refs/heads/#{project.default_branch}")
      merge_request.reload.check_mergeability

      expect(merge_request.latest_merge_request_diff_id).not_to eq(old_diff_id)
      expect(bypassed_policy_names(merge_request)).to contain_exactly(policy_name)
    end
  end

  context 'when the merge request comes from a fork' do
    let_it_be(:forked_project) { fork_project(project, service_account, repository: true) }

    it 'bypasses the policy of the target project' do
      merge_request = create_merge_request_as(service_account, source_project: forked_project)

      expect(bypassed_policy_names(merge_request)).to contain_exactly(policy_name)
    end

    it 'reverts the bypass when someone else pushes to the fork', :aggregate_failures do
      merge_request = create_merge_request_as(service_account, source_project: forked_project)
      spy_on_audits

      push_commit_as(human, merge_request, signed: false)

      expect_blocked_by_policy(merge_request)
      expect_revert_audited(human)
    end
  end

  context 'when the merge request is closed and reopened' do
    it 'keeps the bypass' do
      merge_request = create_merge_request_as(service_account)

      update_merge_request_as(service_account, merge_request, state_event: 'close')
      update_merge_request_as(service_account, merge_request, state_event: 'reopen')

      expect(bypassed_policy_names(merge_request.reload)).to contain_exactly(policy_name)
    end
  end

  context 'when the target branch changes' do
    it 'reverts the bypass', :aggregate_failures do
      merge_request = create_merge_request_as(service_account)
      spy_on_audits

      update_merge_request_as(human, merge_request, target_branch: 'feature')

      expect(merge_request.reload.approval_policy_merge_request_bypass_events).to be_empty
      expect_revert_audited(human)
    end
  end

  context 'when the policy changes after the merge request was created' do
    context 'when the bot is added to bypass_settings' do
      let(:bypass_settings) { { service_accounts: [{ id: other_service_account.id }] } }

      it 'bypasses the policy for the open merge request' do
        merge_request = create_merge_request_as(service_account)
        expect(bypassed_policy_names(merge_request)).to be_empty

        sync_policies([approval_policy(policy_name, { service_accounts: [{ id: service_account.id }] })],
          force_resync: false)

        expect(bypassed_policy_names(merge_request)).to contain_exactly(policy_name)
      end
    end

    context 'when the bot is removed from bypass_settings' do
      it 'reverts the automatic bypass of the open merge request', :aggregate_failures do
        merge_request = create_merge_request_as(service_account)
        spy_on_audits

        sync_policies([approval_policy(policy_name, { service_accounts: [{ id: other_service_account.id }] })],
          force_resync: false)

        expect_blocked_by_policy(merge_request)
        # The policy commit is unsigned and came from no merge request, so who changed it is unknown
        expect_revert_audited(an_instance_of(Gitlab::Audit::UnauthenticatedAuthor))
      end
    end
  end
end
