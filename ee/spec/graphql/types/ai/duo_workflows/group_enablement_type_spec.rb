# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::DuoWorkflows::GroupEnablementType, feature_category: :duo_agent_platform do
  specify { expect(described_class.graphql_name).to eq('DuoWorkflowGroupEnablement') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:foundational_flows_enabled, :enabled_foundational_flows)
  end

  it 'allows :ai_workflows on the type and every field', :aggregate_failures do
    expect(described_class.authorization_scopes).to include(:ai_workflows)

    described_class.fields.each_value do |field|
      expect(field.scopes).to include(:api, :read_api, :ai_workflows), "#{field.name} lacks :ai_workflows"
    end
  end

  it 'skips granular token authorization because the parent authorizes' do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:parent_authorizes]).to eq(%w[read_group])
  end
end
