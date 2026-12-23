# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelSelection::AllowlistAuditor, feature_category: :model_selection do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:model_definitions) do
    {
      'models' => [
        { 'name' => 'Claude Sonnet 4.5', 'identifier' => 'claude_sonnet_4_5' },
        { 'name' => 'Claude Sonnet 3.7', 'identifier' => 'claude-3-7-sonnet-20250219' },
        { 'name' => 'Claude Sonnet 4.0', 'identifier' => 'claude_sonnet_4_20250514' }
      ],
      'unit_primitives' => []
    }
  end

  let(:model_definition_parser) do
    ::Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(model_definitions)
  end

  let(:current_user) { user }
  let(:allowlist_enabled) { true }
  let(:stored_refs) { %w[claude_sonnet_4_5] }
  let(:previously_enabled) { false }
  let(:previous_model_refs) { [] }

  # `claude-3-7-sonnet-20250219` is the chosen model: allowed implicitly, never in `stored_refs`,
  # but expected in every audited list.
  let(:feature_setting) do
    build(:instance_model_selection_feature_setting,
      feature: :duo_agent_platform_agentic_chat,
      offered_model_ref: 'claude-3-7-sonnet-20250219',
      model_allowlist_enabled: allowlist_enabled,
      model_allowlist_gitlab_model_refs: stored_refs)
  end

  let(:scope) { ::Gitlab::Audit::InstanceScope.new }

  subject(:execute) do
    described_class.new(
      feature_setting: feature_setting,
      scope: scope,
      current_user: current_user,
      model_definition_parser: model_definition_parser,
      previously_enabled: previously_enabled,
      previous_model_refs: previous_model_refs
    ).execute
  end

  shared_examples 'records the audit event' do
    it 'records the audit event' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
        name: expected_name,
        author: user,
        scope: scope,
        target: feature_setting,
        target_details: 'Agentic Chat',
        message: expected_message,
        additional_details: expected_additional_details
      ))

      execute
    end
  end

  shared_examples 'does not record an audit event' do
    it 'does not record an audit event' do
      expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

      execute
    end
  end

  context 'when the allowlist is enabled' do
    let(:expected_name) { 'model_selection_allowlist_enabled' }
    let(:expected_message) do
      'Model allowlist for feature duo_agent_platform_agentic_chat enabled ' \
        'with models: Claude Sonnet 4.5, Claude Sonnet 3.7'
    end

    let(:expected_additional_details) do
      {
        feature: 'duo_agent_platform_agentic_chat',
        enabled: true,
        models_list: ['Claude Sonnet 4.5', 'Claude Sonnet 3.7']
      }
    end

    it_behaves_like 'records the audit event'

    context 'when the allowlist holds no models' do
      let(:stored_refs) { [] }
      let(:model_definition_parser) { nil }
      let(:feature_setting) do
        build(:instance_model_selection_feature_setting,
          feature: :duo_agent_platform_agentic_chat,
          offered_model_ref: nil,
          model_allowlist_enabled: true,
          model_allowlist_gitlab_model_refs: [])
      end

      let(:expected_message) { 'Model allowlist for feature duo_agent_platform_agentic_chat enabled' }
      let(:expected_additional_details) do
        { feature: 'duo_agent_platform_agentic_chat', enabled: true, models_list: [] }
      end

      it_behaves_like 'records the audit event'
    end

    context 'when a model ref is not in the model definitions' do
      let(:stored_refs) { %w[removed_model] }

      it 'falls back to the ref' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
          additional_details: hash_including(models_list: ['removed_model', 'Claude Sonnet 3.7'])
        ))

        execute
      end
    end

    context 'when the model definitions are not available' do
      let(:model_definition_parser) { nil }
      let(:feature_setting) do
        build(:instance_model_selection_feature_setting,
          feature: :duo_agent_platform_agentic_chat,
          offered_model_ref: nil,
          model_allowlist_enabled: true,
          model_allowlist_gitlab_model_refs: stored_refs)
      end

      it 'falls back to the ref' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
          additional_details: hash_including(models_list: ['claude_sonnet_4_5'])
        ))

        execute
      end
    end
  end

  context 'when the allowlist is disabled' do
    let(:allowlist_enabled) { false }
    let(:stored_refs) { [] }
    let(:previously_enabled) { true }
    let(:previous_model_refs) { %w[claude_sonnet_4_5 claude-3-7-sonnet-20250219] }

    let(:expected_name) { 'model_selection_allowlist_disabled' }
    let(:expected_message) { 'Model allowlist for feature duo_agent_platform_agentic_chat disabled' }
    let(:expected_additional_details) do
      { feature: 'duo_agent_platform_agentic_chat', enabled: false, models_list: [] }
    end

    it_behaves_like 'records the audit event'
  end

  context 'when models are added to and removed from an enabled allowlist' do
    let(:stored_refs) { %w[claude_sonnet_4_20250514] }
    let(:previously_enabled) { true }
    let(:previous_model_refs) { %w[claude_sonnet_4_5 claude-3-7-sonnet-20250219] }

    let(:expected_name) { 'model_selection_allowlist_updated' }
    let(:expected_message) do
      'Model allowlist for feature duo_agent_platform_agentic_chat updated ' \
        'with models: Claude Sonnet 4.0, Claude Sonnet 3.7'
    end

    let(:expected_additional_details) do
      {
        feature: 'duo_agent_platform_agentic_chat',
        enabled: true,
        models_list: ['Claude Sonnet 4.0', 'Claude Sonnet 3.7'],
        added_models: ['Claude Sonnet 4.0'],
        removed_models: ['Claude Sonnet 4.5']
      }
    end

    it_behaves_like 'records the audit event'
  end

  context 'when an enabled allowlist keeps the same models' do
    let(:previously_enabled) { true }
    let(:previous_model_refs) { %w[claude_sonnet_4_5 claude-3-7-sonnet-20250219] }

    it_behaves_like 'does not record an audit event'
  end

  context 'when a disabled allowlist stays disabled' do
    let(:allowlist_enabled) { false }
    let(:stored_refs) { [] }

    it_behaves_like 'does not record an audit event'
  end

  context 'with group scope' do
    let(:scope) { group }
    let(:feature_setting) do
      build(:ai_namespace_feature_setting,
        feature: :duo_agent_platform_agentic_chat,
        namespace: group,
        offered_model_ref: 'claude-3-7-sonnet-20250219',
        model_allowlist_enabled: true,
        model_allowlist_gitlab_model_refs: stored_refs)
    end

    it 'targets the group and names it in the message' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
        name: 'model_selection_allowlist_enabled',
        scope: group,
        target: group,
        target_details: group.name,
        message: 'Model allowlist for feature duo_agent_platform_agentic_chat enabled ' \
          "for Group with ID #{group.id} with models: Claude Sonnet 4.5, Claude Sonnet 3.7"
      ))

      execute
    end
  end

  context 'without a current user' do
    let(:current_user) { nil }

    it 'records the event with an unauthenticated author' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit)
        .with(hash_including(author: an_instance_of(::Gitlab::Audit::UnauthenticatedAuthor)))

      execute
    end
  end
end
