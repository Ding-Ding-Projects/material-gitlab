# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::RecheckAutomaticBypassWorker, feature_category: :security_policy_management do
  let_it_be(:author) { create(:user, :service_account) }
  let_it_be(:actor) { create(:user) }
  let_it_be(:merge_request) { create(:merge_request, author: author) }

  let(:merge_request_id) { merge_request.id }
  let(:actor_id) { actor.id }
  let(:params) { {} }

  subject(:perform) { described_class.new.perform(merge_request_id, actor_id, params) }

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [merge_request_id, actor_id, params] }
  end

  it 'rechecks the merge request with the actor' do
    expect_next_instance_of(Security::ScanResultPolicies::RecheckAutomaticBypassService,
      merge_request: merge_request, actor: actor, policy_configuration_id: nil) do |service|
      expect(service).to receive(:execute)
    end

    perform
  end

  context 'without an actor' do
    let(:actor_id) { nil }

    it 'rechecks without an actor' do
      expect_next_instance_of(Security::ScanResultPolicies::RecheckAutomaticBypassService,
        merge_request: merge_request, actor: nil, policy_configuration_id: nil) do |service|
        expect(service).to receive(:execute)
      end

      perform
    end
  end

  context 'when the actor does not exist' do
    let(:actor_id) { non_existing_record_id }

    it 'rechecks without an actor' do
      expect_next_instance_of(Security::ScanResultPolicies::RecheckAutomaticBypassService,
        merge_request: merge_request, actor: nil, policy_configuration_id: nil) do |service|
        expect(service).to receive(:execute)
      end

      perform
    end
  end

  context 'with a policy configuration' do
    let(:actor_id) { nil }
    let(:params) { { 'policy_configuration_id' => 5 } }

    it 'rechecks with the policy configuration' do
      expect_next_instance_of(Security::ScanResultPolicies::RecheckAutomaticBypassService,
        merge_request: merge_request, actor: nil, policy_configuration_id: 5) do |service|
        expect(service).to receive(:execute)
      end

      perform
    end
  end

  context 'when enqueued without params' do
    subject(:perform) { described_class.new.perform(merge_request_id, actor_id) }

    it 'rechecks without a policy configuration' do
      expect_next_instance_of(Security::ScanResultPolicies::RecheckAutomaticBypassService,
        merge_request: merge_request, actor: actor, policy_configuration_id: nil) do |service|
        expect(service).to receive(:execute)
      end

      perform
    end
  end

  context 'when the merge request does not exist' do
    let(:merge_request_id) { non_existing_record_id }

    it 'does nothing' do
      expect(Security::ScanResultPolicies::RecheckAutomaticBypassService).not_to receive(:new)

      perform
    end
  end
end
