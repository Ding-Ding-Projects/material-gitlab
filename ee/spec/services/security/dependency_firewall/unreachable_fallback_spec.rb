# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::UnreachableFallback, feature_category: :dependency_firewall do
  let_it_be(:project) { create(:project) }

  subject(:unreachable_fallback) { described_class.new(project) }

  def create_policy(evaluation_failed: nil, enforcement_type: 'enforced', enabled: true)
    content = {
      name: 'fw-policy',
      enabled: enabled,
      enforcement_type: enforcement_type,
      rules: [{ type: 'license', denied: [{ name: 'NTP License' }] }],
      fallback_behavior: ({ evaluation_failed: evaluation_failed } if evaluation_failed)
    }.compact

    create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enabled: enabled,
      content: content)
  end

  describe '#fallback' do
    it 'blocks when no policy applies' do
      expect(unreachable_fallback.fallback).to eq('block')
    end

    it 'blocks for an enforced policy that sets no fallback_behavior' do
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project])

      expect(unreachable_fallback.fallback).to eq('block')
    end

    it 'warns when every policy is warn-only' do
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enforcement_type: 'warn')
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enforcement_type: 'warn')

      expect(unreachable_fallback.fallback).to eq('warn')
    end

    it 'blocks when a warn-only and an enforced policy both apply, since the strictest wins' do
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enforcement_type: 'warn')
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project])

      expect(unreachable_fallback.fallback).to eq('block')
    end

    it 'ignores a disabled enforced policy' do
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enforcement_type: 'warn')
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project], enabled: false)

      expect(unreachable_fallback.fallback).to eq('warn')
    end

    context 'when a policy sets fallback_behavior.evaluation_failed' do
      it 'allows when an enforced policy sets allow' do
        create_policy(evaluation_failed: 'allow')

        expect(unreachable_fallback.fallback).to eq('allow')
      end

      it 'warns when an enforced policy sets warn' do
        create_policy(evaluation_failed: 'warn')

        expect(unreachable_fallback.fallback).to eq('warn')
      end

      it 'warns when a warn-only policy sets block' do
        create_policy(evaluation_failed: 'block', enforcement_type: 'warn')

        expect(unreachable_fallback.fallback).to eq('warn')
      end

      it 'allows when a warn-only policy sets allow' do
        create_policy(evaluation_failed: 'allow', enforcement_type: 'warn')

        expect(unreachable_fallback.fallback).to eq('allow')
      end

      it 'blocks when one policy allows and another blocks, since the strictest wins' do
        create_policy(evaluation_failed: 'allow')
        create_policy(evaluation_failed: 'block')

        expect(unreachable_fallback.fallback).to eq('block')
      end

      it 'warns when one policy allows and another warns, since the strictest wins' do
        create_policy(evaluation_failed: 'allow')
        create_policy(evaluation_failed: 'warn')

        expect(unreachable_fallback.fallback).to eq('warn')
      end

      it 'ignores the setting of a disabled policy' do
        create_policy(evaluation_failed: 'allow')
        create_policy(evaluation_failed: 'block', enabled: false)

        expect(unreachable_fallback.fallback).to eq('allow')
      end
    end
  end
end
