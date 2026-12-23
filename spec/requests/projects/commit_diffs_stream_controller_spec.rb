# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Commit diffs stream', feature_category: :source_code_management do
  let_it_be(:project) { create(:project, :public, :repository) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let(:commit_with_two_diffs) { project.commit("874797c3a73b60d2187ed6e2fcabd289ff75171e") }
  let(:offset) { 0 }
  let(:diff_files) { commit_with_two_diffs.diffs.diff_files }

  before do
    sign_in(user)
  end

  describe 'GET diffs_stream' do
    before do
      stub_feature_flags(rapid_diffs_diff_blobs: false)
    end

    def go(**extra_params)
      params = {
        namespace_id: project.namespace,
        project_id: project,
        id: commit_with_two_diffs.id,
        offset: offset
      }

      get diffs_stream_namespace_project_commit_path(params.merge(extra_params))
    end

    it 'includes all diffs' do
      go

      streamed_content = response.body

      commit_with_two_diffs.diffs.diff_files.each do |diff_file|
        expect(streamed_content).to include(diff_file.new_path)
      end
    end

    context 'when Current.token_info is set' do
      let(:token_info) do
        {
          token_type: 'OauthAccessToken', token_id: 1, token_application_id: 2, token_granularity: 'legacy',
          token_scopes: [:api, :mcp]
        }
      end

      let(:payloads) { [] }

      before do
        allow(::Current).to receive(:token_info).and_return(token_info)

        allow_next_instance_of(::Projects::CommitDiffsStreamController) do |controller|
          allow(controller).to receive(:append_info_to_payload).and_wrap_original do |method, payload|
            method.call(payload)
            payloads << payload
          end
        end
      end

      it 'logs the token in the payload of the streamed response' do
        go

        expect(response).to have_gitlab_http_status(:success)
        expect(payloads.size).to eq(1)
        expect(payloads.first).to include(
          token_type: 'OauthAccessToken', token_id: 1, token_application_id: 2, token_granularity: 'legacy',
          token_scopes: [:api, :mcp], token_has_mcp_scope: true
        )
      end
    end

    include_examples 'diffs stream tests'

    it_behaves_like 'diffs stream tests for anonymous users', ::Projects::CommitDiffsStreamController

    it_behaves_like 'diffs stream tests with a relative URL root', ::Projects::CommitDiffsStreamController

    include_examples 'with rapid_diffs_diff_blobs enabled'

    context 'with environment' do
      let(:environment) { create(:environment, project: project, external_url: 'https://example.com') }

      before do
        allow_next_instance_of(Environments::EnvironmentsByDeploymentsFinder) do |finder|
          allow(finder).to receive(:execute).and_return([environment])
        end

        allow(project).to receive(:public_path_for_source_path).and_return('public/file.html')
      end

      it 'includes environment link in response' do
        go

        expect(response.body).to include(environment.formatted_external_url)
      end
    end

    context 'without environment' do
      it 'does not include environment link in response' do
        go

        expect(response.body).not_to include('View on')
      end
    end
  end
end
