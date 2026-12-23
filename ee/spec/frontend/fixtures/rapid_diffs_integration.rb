# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Rapid Diffs merge request Integration (fixtures)', type: :request, feature_category: :code_review_workflow do
  include JavaScriptFixturesHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, :with_namespace, maintainer_of: project) }
  # `improve/awesome...markdown` changes 7 files: the page renders the first 5, the stream the rest.
  let_it_be(:merge_request) { create(:merge_request, :rebased, source_project: project) }

  let(:app_data) do
    get diffs_project_merge_request_path(project, merge_request)

    Gitlab::Json::SafeParser.parse(Nokogiri::HTML(integration_session.response.body).at_css('[data-rapid-diffs]')['data-app-data'])
  end

  before do
    sign_in(user)
  end

  it 'rapid_diffs/integration/merge_request_diffs_page.html' do
    get diffs_project_merge_request_path(project, merge_request)

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.body).to include('id="js-vue-mr-discussions"', 'data-stream-remaining-diffs')
    expect(response.body.scan('<diff-file ').size).to eq(5)
  end

  it 'rapid_diffs/integration/diff_files_metadata.json' do
    get app_data['diff_files_endpoint']

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response['diff_files'].size).to eq(7)
  end

  it 'rapid_diffs/integration/drafts.json' do
    get project_merge_request_drafts_path(project, merge_request, format: :json)

    expect(response).to have_gitlab_http_status(:ok)
  end

  context 'with a failed Duo session on a diff note' do
    let_it_be(:session_workflow) do
      item_version = create(:ai_catalog_item_version, item: create(:ai_catalog_item, :agent, name: 'Developer Agent'))

      create(:duo_workflows_workflow, :failed, project: project, user: user, drop_reason: 'job_failed',
        ai_catalog_item_version: item_version)
    end

    let_it_be(:session_note) do
      diff_file = merge_request.diffs.diff_files.first
      position = Gitlab::Diff::Position.new(
        old_path: diff_file.old_path,
        new_path: diff_file.new_path,
        new_line: diff_file.diff_lines.find(&:added?).new_pos,
        diff_refs: merge_request.diff_refs
      )

      create(:diff_note_on_merge_request, noteable: merge_request, project: project, author: user, position: position)
    end

    before_all do
      create(:duo_workflows_workflow_note, workflow: session_workflow, note: session_note, link_type: :triggered)
    end

    before do
      stub_ee_application_setting(duo_features_enabled: true)
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
      allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
        allow(authorizer).to receive(:allowed_to_use?).and_return(true)
      end
    end

    it 'rapid_diffs/integration/discussions_with_failed_session.json' do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      note = json_response.flat_map { |discussion| discussion['notes'] }.first

      expect(note).to include(
        'duo_session_status' => 'failed',
        'duo_session_agent_name' => 'Developer Agent',
        'duo_session_failure_cause' => be_present
      )
    end
  end

  # Recorded as is: the fixture helper reparses HTML responses, which would rewrite the stream.
  describe 'diffs stream' do
    let(:response) do
      get app_data['diffs_stream_url']

      integration_session.response.body
    end

    it 'rapid_diffs/integration/diffs_stream.html' do
      expect(response.scan('<diff-file ').size).to eq(2)
    end
  end
end
