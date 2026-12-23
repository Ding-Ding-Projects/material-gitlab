# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ExternalAgents::Identities::RevokeService, feature_category: :software_composition_analysis do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:other_user) { create(:user, developer_of: project) }

  let(:identity) { create(:ai_agent_identity, user: user, project: project) }

  subject(:service) { described_class.new(identity: identity, current_user: user) }

  def glab_session(for_identity: identity, **attributes)
    create(:ai_governance_session, :external, namespace: project.project_namespace, project: project, user: user,
      source: :claude_code_glab, agent_identity_id: for_identity.id, **attributes)
  end

  describe '#execute' do
    before do
      stub_ability(user, project, revoke_ai_agent_identity: true)
    end

    it 'revokes the identity and returns success' do
      freeze_time do
        result = service.execute

        expect(result).to be_success
        expect(result.payload[:identity]).to eq(identity)
        expect(identity.reload.revoked_at).to eq(Time.current)
      end
    end

    it 'records an audit event' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
        name: 'ai_agent_identity_revoked',
        author: user,
        scope: project,
        target: identity,
        target_details: "#{identity.agent_type} agent identity",
        message: "Revoked #{identity.agent_type} agent identity with id #{identity.id}"
      )

      service.execute
    end

    it 'stops the open sessions of the identity and records their end' do
      session = glab_session(status: :running)
      finished = glab_session(status: :finished, session_finished_at: 1.hour.ago)

      expect(::Ai::ExternalAgents::Sessions::AuditEventService).to receive(:new)
        .with(session: session, kind: :ended).once.and_call_original

      service.execute

      expect(session.reload).to be_stopped
      expect(finished.reload).to be_finished
    end

    it 'records an end for every open session' do
      sessions = Array.new(3) { glab_session(status: :running) }

      sessions.each do |session|
        expect(::Ai::ExternalAgents::Sessions::AuditEventService).to receive(:new)
          .with(session: session, kind: :ended).once.and_call_original
      end

      service.execute

      expect(sessions.map { |session| session.reload.status }).to all(eq('stopped'))
    end

    it 'does not add queries for each stopped session', :request_store do
      warm_up_identity = create(:ai_agent_identity, user: user, project: project)
      glab_session(for_identity: warm_up_identity, status: :running)
      described_class.new(identity: warm_up_identity, current_user: user).execute

      2.times { glab_session(status: :running) }
      control = ActiveRecord::QueryRecorder.new { service.execute }

      other_identity = create(:ai_agent_identity, user: user, project: project)
      4.times { glab_session(for_identity: other_identity, status: :running) }

      expect { described_class.new(identity: other_identity, current_user: user).execute }
        .not_to exceed_query_limit(control)
    end

    context 'when the identity is already revoked' do
      let(:revoked_at) { 1.day.ago.change(usec: 0) }
      let(:identity) { create(:ai_agent_identity, user: user, project: project, revoked_at: revoked_at) }

      it 'returns success without changing revoked_at or recording an audit event' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        result = service.execute

        expect(result).to be_success
        expect(identity.reload.revoked_at).to eq(revoked_at)
      end

      it 'stops sessions that an earlier revoke left open, reading them back from the primary' do
        session = glab_session(status: :created)

        expect(::Gitlab::Database::LoadBalancing::SessionMap.current(::Ai::Governance::Session.load_balancer))
          .to receive(:use_primary).and_call_original
        expect_next_instance_of(
          ::Ai::ExternalAgents::Sessions::AuditEventService, session: session, kind: :ended
        ) do |audit|
          expect(audit).to receive(:execute)
        end

        service.execute

        expect(session.reload).to be_stopped
      end
    end

    context 'when another call revoked the identity after it was loaded' do
      let(:revoked_at) { 1.day.ago.change(usec: 0) }

      before do
        identity
        ::Ai::ExternalAgents::AgentIdentity.id_in(identity.id).update_all(revoked_at: revoked_at)
      end

      it 'records no audit event and returns the stored revoked_at' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        result = service.execute

        expect(result).to be_success
        expect(result.payload[:identity].revoked_at).to eq(revoked_at)
      end
    end

    context 'when the user is not allowed to revoke agent identities' do
      before do
        stub_ability(user, project, revoke_ai_agent_identity: false)
      end

      it 'returns a forbidden error and does not revoke the identity' do
        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
        expect(identity.reload.revoked_at).to be_nil
      end
    end

    context 'when the identity belongs to another user' do
      let(:identity) { create(:ai_agent_identity, user: other_user, project: project) }

      it 'returns a forbidden error and does not revoke the identity' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
        expect(identity.reload.revoked_at).to be_nil
      end
    end
  end
end
