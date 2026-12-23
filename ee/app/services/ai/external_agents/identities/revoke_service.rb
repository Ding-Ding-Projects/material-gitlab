# frozen_string_literal: true

module Ai
  module ExternalAgents
    module Identities
      class RevokeService
        def initialize(identity:, current_user:)
          @identity = identity
          @current_user = current_user
        end

        def execute
          return ServiceResponse.error(message: 'Unauthorized', reason: :forbidden) unless authorized?

          audit_revocation if !identity.revoked? && identity.revoke!

          # Runs on every call, so a retry stops sessions that a failed earlier call left open.
          stop_open_sessions

          ServiceResponse.success(payload: { identity: identity })
        end

        private

        attr_reader :identity, :current_user

        def authorized?
          identity.user_id == current_user.id &&
            Ability.allowed?(current_user, :revoke_ai_agent_identity, identity.project)
        end

        def stop_open_sessions
          stopped_ids = ::Ai::Governance::Session.stop_open_for_agent_identity!(identity.id)
          return if stopped_ids.empty?

          # A replica may not have the stopped rows yet, and an ended event needs session_finished_at.
          ::Gitlab::Database::LoadBalancing::SessionMap.current(::Ai::Governance::Session.load_balancer).use_primary do
            ::Ai::Governance::Session.id_in(stopped_ids).preload_project_organization.find_each do |session|
              ::Ai::ExternalAgents::Sessions::AuditEventService.new(session: session, kind: :ended).execute
            end
          end
        end

        def audit_revocation
          ::Gitlab::Audit::Auditor.audit(
            name: 'ai_agent_identity_revoked',
            author: current_user,
            scope: identity.project,
            target: identity,
            target_details: "#{identity.agent_type} agent identity",
            message: "Revoked #{identity.agent_type} agent identity with id #{identity.id}"
          )
        end
      end
    end
  end
end
