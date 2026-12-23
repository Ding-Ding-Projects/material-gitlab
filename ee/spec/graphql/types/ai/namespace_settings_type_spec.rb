# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['AiNamespaceSettings'], feature_category: :chat_engine do
  it 'has specific fields' do
    expected_fields = %w[
      aiCatalogRestrictedToGroupHierarchy
      duoWorkflowMcpEnabled
      promptInjectionProtectionLevel
      duoProjectMemoryEnabled
      webSearchEnabled
      fileAttachmentsAllowed
      externalAgentAuditEventContentEnabled
    ]

    expect(described_class).to include_graphql_fields(*expected_fields)
  end

  describe 'duoWorkflowMcpEnabled field' do
    it 'returns a boolean' do
      field = described_class.fields['duoWorkflowMcpEnabled']
      expect(field.type).to be_a(GraphQL::Schema::NonNull)
      expect(field.type.of_type).to eq(GraphQL::Types::Boolean)
    end
  end

  describe 'promptInjectionProtectionLevel field' do
    it 'returns the PromptInjectionProtectionLevel enum' do
      field = described_class.fields['promptInjectionProtectionLevel']
      expect(field.type).to be_a(GraphQL::Schema::NonNull)
      expect(field.type.of_type).to eq(GitlabSchema.types['PromptInjectionProtectionLevel'])
    end
  end

  describe 'externalAgentAuditEventContentEnabled field' do
    include GraphqlHelpers

    it "returns a top-level group's own value" do
      group = create(:group)
      group.ai_settings.update!(external_agent_audit_event_content_enabled: false)

      value = resolve_field(:external_agent_audit_event_content_enabled, group.ai_settings,
        current_user: create(:user))

      expect(value).to be(false)
    end

    it "returns the top-level group's value for a subgroup" do
      group = create(:group)
      subgroup = create(:group, parent: group)
      group.ai_settings.update!(external_agent_audit_event_content_enabled: false)

      value = resolve_field(:external_agent_audit_event_content_enabled, subgroup.ai_settings,
        current_user: create(:user))

      expect(value).to be(false)
    end
  end

  describe 'fileAttachmentsAllowed field' do
    include GraphqlHelpers

    let_it_be(:user) { create(:user) }
    let_it_be(:group) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: group) }

    def resolve_for(namespace)
      resolve_field(:file_attachments_allowed, namespace.ai_settings, current_user: user)
    end

    it 'returns a boolean' do
      field = described_class.fields['fileAttachmentsAllowed']
      expect(field.type).to be_a(GraphQL::Schema::NonNull)
      expect(field.type.of_type).to eq(GraphQL::Types::Boolean)
    end

    it 'answers for the namespace and the current user' do
      expect(::Ai::FileAttachments).to receive(:allowed?).with(subgroup, user: user).and_return(false)

      expect(resolve_for(subgroup)).to be(false)
    end

    context 'on GitLab.com', :saas do
      it 'returns true by default' do
        expect(resolve_for(subgroup)).to be(true)
      end

      it "returns the top-level group's value for a subgroup" do
        other_group = create(:group)
        create(:namespace_ai_settings, namespace: other_group, duo_workflow_file_attachments_enabled: false)

        expect(resolve_for(create(:group, parent: other_group))).to be(false)
      end

      it 'returns false when the feature flag is off for the user' do
        stub_feature_flags(dap_web_chat_file_attachments: false)

        expect(resolve_for(subgroup)).to be(false)
      end
    end
  end

  describe 'duoProjectMemoryEnabled field' do
    include GraphqlHelpers

    it "returns the top-level group's value for a subgroup" do
      group = create(:group)
      subgroup = create(:group, parent: group)
      group.ai_settings.update!(duo_project_memory_enabled: true)

      value = resolve_field(:duo_project_memory_enabled, subgroup.ai_settings,
        current_user: create(:user))

      expect(value).to be(true)
    end
  end

  describe 'webSearchEnabled field' do
    it 'returns a boolean' do
      field = described_class.fields['webSearchEnabled']
      expect(field.type).to be_a(GraphQL::Schema::NonNull)
      expect(field.type.of_type).to eq(GraphQL::Types::Boolean)
    end
  end

  describe 'fields with :ai_workflows scope' do
    %w[duoWorkflowMcpEnabled promptInjectionProtectionLevel webSearchEnabled].each do |field_name|
      it "includes :ai_workflows scope for the #{field_name} field" do
        field = described_class.fields[field_name]
        expect(field.instance_variable_get(:@scopes)).to include(:ai_workflows)
      end
    end
  end

  describe 'authorization_scopes' do
    it 'includes :ai_workflows in authorization scopes' do
      expect(described_class.authorization_scopes).to eq([:api, :read_api, :ai_workflows])
    end
  end
end
