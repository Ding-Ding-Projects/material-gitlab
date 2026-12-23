# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Security MCP tools selected for a custom agent', feature_category: :mcp_server do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:access_token) { create(:oauth_access_token, user: user, scopes: [:mcp]) }
  let_it_be(:agent_version) do
    create(:ai_catalog_agent_version, definition: {
      'system_prompt' => 'Triage vulnerabilities',
      'tools' => [],
      'user_prompt' => '',
      'mcp_tools' => ['list_vulnerabilities']
    })
  end

  def picker_tool_names
    post_graphql("{ #{query_nodes('AiCatalogMcpTools', 'name')} }", current_user: user)
    graphql_data_at(:ai_catalog_mcp_tools, :nodes).pluck('name')
  end

  def agent_tools_header
    Ai::DuoWorkflows::McpConfigService.new(user, 'token', ai_catalog_item_version_id: agent_version.id)
      .execute.dig(:gitlab, :Headers, :'X-Gitlab-Enabled-Mcp-Server-Tools')
  end

  def listed_tool_names(header)
    post api('/mcp', user, oauth_access_token: access_token),
      params: { jsonrpc: '2.0', method: 'tools/list', id: '1' },
      headers: { 'X-Gitlab-Enabled-Mcp-Server-Tools' => header }
    json_response['result']['tools'].pluck('name')
  end

  context 'when the license includes the security dashboard' do
    before do
      stub_licensed_features(security_dashboard: true)
    end

    it 'offers the tool and delivers it to the agent', :aggregate_failures do
      header = agent_tools_header

      expect(picker_tool_names).to include('list_vulnerabilities')
      expect(header.split(',')).to include('list_vulnerabilities')
      expect(listed_tool_names(header)).to include('list_vulnerabilities')
    end
  end

  context 'when the license does not include the security dashboard' do
    before do
      stub_licensed_features(security_dashboard: false)
    end

    it 'neither offers the tool in the picker nor delivers it to the agent', :aggregate_failures do
      header = agent_tools_header

      expect(picker_tool_names).not_to include('list_vulnerabilities')
      expect(listed_tool_names(header)).not_to include('list_vulnerabilities')
    end
  end
end
