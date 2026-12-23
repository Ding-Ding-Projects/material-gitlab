# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::AutomaticMergeRequestBypass, feature_category: :security_policy_management do
  describe '.enabled?' do
    let_it_be(:project) { create(:project) }

    subject(:enabled) { described_class.enabled?(project) }

    context 'when security_orchestration_policies is licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: true)
      end

      it { is_expected.to be(true) }

      context 'when the merge_request_approval_policy_auto_bypass feature flag is disabled' do
        before do
          stub_feature_flags(merge_request_approval_policy_auto_bypass: false)
        end

        it { is_expected.to be(false) }
      end

      context 'when the feature flag is enabled for a different project' do
        before do
          stub_feature_flags(merge_request_approval_policy_auto_bypass: build_stubbed(:project))
        end

        it { is_expected.to be(false) }
      end
    end

    context 'when security_orchestration_policies is not licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: false)
      end

      it { is_expected.to be(false) }
    end
  end

  describe '.eligible_author?' do
    subject(:eligible_author) { described_class.eligible_author?(user) }

    context 'with a service account' do
      let(:user) { build_stubbed(:user, :service_account) }

      it { is_expected.to be(true) }
    end

    context 'with a project bot' do
      let(:user) { build_stubbed(:user, :project_bot) }

      it { is_expected.to be(true) }
    end

    context 'with an AI service account' do
      let(:user) { build_stubbed(:user, :ai_service_account) }

      it { is_expected.to be(false) }
    end

    context 'with a human' do
      let(:user) { build_stubbed(:user) }

      it { is_expected.to be(false) }
    end

    context 'without a user' do
      let(:user) { nil }

      it { is_expected.to be(false) }
    end
  end

  describe '.recheck_applicable?' do
    let_it_be(:project) { create(:project) }

    let(:merge_request) { build_stubbed(:merge_request, source_project: project, author: author) }

    subject(:recheck_applicable) { described_class.recheck_applicable?(merge_request) }

    before do
      stub_licensed_features(security_orchestration_policies: true)
    end

    context 'when the author is a service account' do
      let(:author) { build_stubbed(:user, :service_account) }

      it { is_expected.to be(true) }

      context 'when automatic bypass is not enabled' do
        before do
          stub_feature_flags(merge_request_approval_policy_auto_bypass: false)
        end

        it { is_expected.to be(false) }
      end
    end

    context 'when the author is a project bot' do
      let(:author) { build_stubbed(:user, :project_bot) }

      it { is_expected.to be(true) }
    end

    context 'when the author is a human' do
      let(:author) { build_stubbed(:user) }

      it { is_expected.to be(false) }
    end

    context 'when the merge request has no author' do
      let(:author) { nil }

      it { is_expected.to be(false) }
    end
  end

  describe '.schedule_recheck' do
    let_it_be(:project) { create(:project) }
    let_it_be(:actor) { create(:user) }

    let(:merge_request) { build_stubbed(:merge_request, source_project: project, author: author) }

    subject(:schedule_recheck) { described_class.schedule_recheck(merge_request, actor: actor) }

    before do
      stub_licensed_features(security_orchestration_policies: true)
    end

    context 'when the author is a bot' do
      let(:author) { build_stubbed(:user, :service_account) }

      it 'schedules a recheck with the actor' do
        expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker)
          .to receive(:perform_async).with(merge_request.id, actor.id, {})

        schedule_recheck
      end

      context 'without an actor' do
        subject(:schedule_recheck) { described_class.schedule_recheck(merge_request) }

        it 'schedules a recheck without an actor' do
          expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker)
            .to receive(:perform_async).with(merge_request.id, nil, {})

          schedule_recheck
        end
      end

      context 'with a policy configuration' do
        subject(:schedule_recheck) { described_class.schedule_recheck(merge_request, policy_configuration_id: 5) }

        it 'schedules a recheck with the policy configuration' do
          expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker)
            .to receive(:perform_async).with(merge_request.id, nil, { 'policy_configuration_id' => 5 })

          schedule_recheck
        end
      end
    end

    context 'when the author is a human' do
      let(:author) { build_stubbed(:user) }

      it 'does not schedule a recheck' do
        expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker).not_to receive(:perform_async)

        schedule_recheck
      end
    end
  end

  describe '.schedule_push_rechecks' do
    let_it_be(:project) { create(:project, :repository) }
    let_it_be(:actor) { create(:user) }
    let_it_be(:bot) { create(:user, :service_account) }
    let_it_be(:bot_merge_request) { create(:merge_request, :unique_branches, source_project: project, author: bot) }
    let_it_be(:human_merge_request) { create(:merge_request, :unique_branches, source_project: project) }
    let_it_be(:stale_merge_request) { create(:merge_request, :unique_branches, source_project: project, author: bot) }
    let_it_be(:current_merge_request) do
      create(:merge_request, :unique_branches, source_project: project, author: bot)
    end

    let(:source_branch_merge_requests) { MergeRequest.id_in([bot_merge_request, human_merge_request]).to_a }
    let(:target_branch_merge_requests) { MergeRequest.id_in([stale_merge_request, current_merge_request]) }

    subject(:schedule_push_rechecks) do
      described_class.schedule_push_rechecks(
        project, source_branch_merge_requests, target_branch_merge_requests, actor: actor
      )
    end

    before_all do
      create(:approval_policy_merge_request_bypass_event, project: project, merge_request: stale_merge_request,
        merge_request_diff: stale_merge_request.merge_request_diff)
      create(:merge_request_diff, merge_request: stale_merge_request)
      create(:approval_policy_merge_request_bypass_event, project: project, merge_request: current_merge_request,
        merge_request_diff: current_merge_request.merge_request_diff)
    end

    before do
      stub_licensed_features(security_orchestration_policies: true)
      allow(Security::ScanResultPolicies::RecheckAutomaticBypassWorker).to receive(:perform_async)
    end

    it 'schedules rechecks for the bot merge requests of the pushed branch and the stale ones targeting it' do
      schedule_push_rechecks

      expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker)
        .to have_received(:perform_async).with(bot_merge_request.id, actor.id, {})
      expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker)
        .to have_received(:perform_async).with(stale_merge_request.id, actor.id, {})
      expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker).to have_received(:perform_async).twice
    end

    context 'when automatic bypass is not enabled' do
      before do
        stub_feature_flags(merge_request_approval_policy_auto_bypass: false)
      end

      it 'does not schedule a recheck' do
        schedule_push_rechecks

        expect(Security::ScanResultPolicies::RecheckAutomaticBypassWorker).not_to have_received(:perform_async)
      end
    end
  end
end
