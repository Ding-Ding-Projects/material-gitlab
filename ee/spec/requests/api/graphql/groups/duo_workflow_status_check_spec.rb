# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'querying duoWorkflowStatusCheck on a group', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:root) do
    create(:group, :private, developers: [user]) do |group|
      group.namespace_settings.update!(duo_foundational_flows_enabled: true)
    end
  end

  let_it_be(:subgroup) { create(:group, :private, parent: root) }
  let_it_be(:oauth_access_token) { create(:oauth_access_token, user: user, scopes: [:ai_workflows]) }
  let_it_be(:flow) do
    create(:ai_catalog_item, :with_foundational_flow_reference, foundational_flow_reference: 'bl_security/experimental')
  end

  let(:fields) { 'duoWorkflowStatusCheck { foundationalFlowsEnabled enabledFoundationalFlows }' }

  before_all do
    create(:ai_catalog_enabled_foundational_flow, namespace: root, catalog_item: flow)
  end

  def query_status(group, token: oauth_access_token)
    post_graphql(graphql_query_for(:group, { full_path: group.full_path }, fields),
      token: { oauth_access_token: token })

    expect(graphql_errors).to be_nil
    graphql_data_at(:group, :duo_workflow_status_check)
  end

  it 'returns the group settings for an ai_workflows token' do
    expect(query_status(root)).to eq(
      'foundationalFlowsEnabled' => true, 'enabledFoundationalFlows' => ['bl_security/experimental']
    )
  end

  it 'falls back to the parent group for a subgroup with no settings of its own' do
    expect(query_status(subgroup)).to eq(
      'foundationalFlowsEnabled' => true, 'enabledFoundationalFlows' => ['bl_security/experimental']
    )
  end

  it 'lists no flows when foundational flows are off for the group' do
    NamespaceSetting.find(subgroup.id).update!(duo_foundational_flows_enabled: false)

    expect(query_status(subgroup)).to eq('foundationalFlowsEnabled' => false, 'enabledFoundationalFlows' => [])
  end

  it 'returns no group for a user who cannot read it' do
    outsider_token = create(:oauth_access_token, user: create(:user), scopes: [:ai_workflows])

    query_status(root, token: outsider_token)

    expect(graphql_data['group']).to be_nil
  end

  it 'can be requested for at most 10 groups in one query', :aggregate_failures do
    query_for = ->(count) do
      aliases = Array.new(count) { |i| %(g#{i}: group(fullPath: "#{root.full_path}") { #{fields} }) }
      post_graphql("query { #{aliases.join("\n")} }", token: { oauth_access_token: oauth_access_token })
    end

    query_for.call(10)
    expect(graphql_errors).to be_nil

    query_for.call(11)
    expect(graphql_errors.pluck('message'))
      .to include('"duoWorkflowStatusCheck" field can be requested only for 10 Group(s) at a time.')
  end
end
