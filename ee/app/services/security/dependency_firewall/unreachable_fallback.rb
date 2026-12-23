# frozen_string_literal: true

module Security
  module DependencyFirewall
    # What a client does with a package it cannot evaluate because GitLab is unreachable, resolved
    # across the policies {PolicyEvaluator} would apply. The strictest policy wins.
    #
    # The answer is per project, so it reads no bypass settings: clients share the saved answer
    # between callers, for example through the CI cache.
    class UnreachableFallback
      include Gitlab::Utils::StrongMemoize

      ALLOW = 'allow'
      WARN = 'warn'
      BLOCK = 'block'
      STRICTNESS = [ALLOW, WARN, BLOCK].freeze
      EXPIRY = 24.hours

      # @param project [Project]
      def initialize(project)
        @project = project
      end

      # @return [String] one of {ALLOW}, {WARN} or {BLOCK}
      def fallback
        return BLOCK if policies.empty?

        policies.map { |policy| capped_fallback(policy) }.max_by { |fallback| STRICTNESS.index(fallback) }
      end

      # @return [ActiveSupport::TimeWithZone] until when a client can reuse {#fallback} while GitLab is unreachable
      def expires_at
        EXPIRY.from_now
      end

      private

      attr_reader :project

      # @return [Array<Security::Policy>]
      def policies
        project.security_policies.enabled.type_dependency_firewall_policy.to_a
      end
      strong_memoize_attr :policies

      # @note A warn-only policy never blocks a package it evaluates, so it doesn't block one it can't.
      # @param policy [Security::Policy]
      # @return [String]
      def capped_fallback(policy)
        fallback = policy_fallback(policy)
        return fallback unless policy.warn_mode? && fallback == BLOCK

        WARN
      end

      def policy_fallback(policy)
        policy.dependency_firewall_policy.fallback_behavior.action_for(:evaluation_failed)
      end
    end
  end
end
