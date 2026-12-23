# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::GetWikiPageService, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:project, freeze: false) { create(:project, :public) }
  let_it_be(:wiki_page_meta) { create(:wiki_page_meta, :for_wiki_page, container: project) }

  let_it_be(:arguments) { { slug: wiki_page_meta.canonical_slug, project_id: project.full_path } }

  let(:service) { described_class.new(name: 'get_wiki_page') }
  let(:request) { Grape::Request.new(Rack::MockRequest.env_for('/api/v4/mcp')) }

  before_all do
    project.add_developer(user)
  end

  before do
    service.set_cred(current_user: user)
  end

  describe 'class configuration' do
    it 'inherits from GraphqlService' do
      expect(described_class.superclass).to eq(Mcp::Tools::Base::GraphqlService)
    end

    it 'registers version 0.1.0' do
      expect(described_class.available_versions).to include('0.1.0')
    end

    it 'locks the description' do
      expect(described_class.version_metadata('0.1.0')[:description]).to eq(
        'Get a wiki page, including its content and user_notes_count, from a GitLab project or group. ' \
          'Identify the container with exactly one of project_id or group_id. Pass include: ' \
          '["discussions"] to return comment threads with paginated cursor navigation (up to 100 notes per ' \
          'thread, without byte truncation). For large pages, use offset and limit to read content in 32 KiB ' \
          'windows; when content is partial, system_instruction gives the next offset.'
      )
    end

    it 'has readOnlyHint annotation' do
      expect(service.annotations[:readOnlyHint]).to be(true)
    end
  end

  describe 'input schema' do
    it 'locks the full input schema for version 0.1.0' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[slug],
        properties: {
          slug: {
            type: 'string',
            description: 'URL slug of the wiki page.'
          },
          project_id: {
            type: 'string',
            description: 'ID or path of the project. Required if group_id is not provided.'
          },
          group_id: {
            type: 'string',
            description: 'ID or path of the group. Required if project_id is not provided.'
          },
          offset: {
            type: 'integer',
            description: 'Zero-indexed line number to start reading from. ' \
              'Omit to start at the beginning of the page.',
            minimum: 0
          },
          line_byte_offset: {
            type: 'integer',
            description: 'Byte position in the line at offset to start from. ' \
              'Use the value system_instruction gives after a long line is cut.',
            minimum: 0
          },
          limit: {
            type: 'integer',
            description: 'Maximum number of lines to return. The maximum is 2000.',
            minimum: 1,
            maximum: 2000
          },
          include: {
            type: 'array',
            description: 'Additional sections to include: discussions (comment threads and replies). ' \
              'The 32 KiB window limit applies only to page content, not discussions; each thread returns ' \
              'up to 100 notes with full bodies (check notes.pageInfo.hasNextPage for truncated threads). ' \
              'Omit to return only the wiki page and user_notes_count (which includes internal notes ' \
              'the caller cannot view in discussions).',
            items: {
              type: 'string',
              enum: %w[discussions]
            },
            maxItems: 1
          },
          **Mcp::Tools::Concerns::CursorPagination.input_schema_params(
            items: 'discussions',
            prefix: 'discussions_',
            applies_to: 'discussions is in include'
          )
        }
      })
    end

    it 'rejects unknown arguments' do
      expect(service.input_schema[:additionalProperties]).to be(false)
    end
  end

  describe '#execute' do
    let_it_be(:params) { { arguments: arguments } }

    context 'with version 0.1.0' do
      it 'executes graphql tool with arguments' do
        expect(service).to receive(:execute_graphql_tool).with(arguments)

        service.execute(params: { arguments: arguments })
      end
    end

    it 'retrieves the wiki page from the project', :aggregate_failures do
      result = service.execute(request: request, params: params)

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to include(
        'title' => wiki_page_meta.title,
        'user_notes_count' => 0
      )
      expect(result[:structuredContent]).not_to have_key('discussions')
    end

    it 'instantiates the tool with the resolved version and arguments' do
      expect(Mcp::Tools::Wikis::GetWikiPageTool).to receive(:new).with(
        current_user: user,
        params: params[:arguments],
        version: '0.1.0',
        access_token: nil,
        request: request
      ).and_call_original

      service.execute(request: request, params: params)
    end

    context 'when the page is larger than one window' do
      let_it_be(:content) { "#{'a' * 40}\nshort\nlast\n" }
      let_it_be(:long_page) { create(:wiki_page, container: project, content: content) }

      before do
        stub_const('Mcp::Tools::Concerns::LineWindow::MAX_WINDOW_BYTES', 16)
      end

      it 'rebuilds the page when the caller follows each system_instruction', :aggregate_failures do
        arguments = { slug: long_page.slug, project_id: project.full_path, limit: 1 }
        instructions = []
        rebuilt = +''

        loop do
          payload = service.execute(request: request, params: { arguments: arguments })[:structuredContent]
          rebuilt << payload['content']
          break unless payload['system_instruction']

          instructions << payload['system_instruction']
          continuation = Gitlab::Json::SafeParser.parse(payload['system_instruction'][/\{.*\}/])
          arguments = arguments.merge(continuation.symbolize_keys)
        end

        expect(rebuilt).to eq(content)
        expect(instructions).to include(
          a_string_including('{"offset": 0, "line_byte_offset": 16}'),
          a_string_including('{"offset": 1, "limit": 1, "line_byte_offset": 0}')
        )
      end
    end

    context 'when include contains discussions' do
      let_it_be(:discussed_meta, freeze: false) { create(:wiki_page_meta, :for_wiki_page, container: project) }
      let_it_be(:first_comment) do
        create(
          :discussion_note_on_wiki_page,
          noteable: discussed_meta,
          project: project,
          author: user,
          note: 'First question'
        )
      end

      let_it_be(:reply_comment) do
        create(
          :discussion_note_on_wiki_page,
          in_reply_to: first_comment,
          author: user,
          note: 'Follow-up reply'
        )
      end

      let_it_be(:second_comment) do
        create(
          :discussion_note_on_wiki_page,
          noteable: discussed_meta,
          project: project,
          author: user,
          note: 'Second thread'
        )
      end

      let(:params) do
        {
          arguments: {
            slug: discussed_meta.canonical_slug,
            project_id: project.full_path,
            include: ['discussions']
          }
        }
      end

      it 'returns user_notes_count and paginated discussions', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(false)
        payload = result[:structuredContent]
        expect(payload['user_notes_count']).to eq(3)
        expect(payload['discussions']['nodes'].size).to eq(2)
        expect(payload['discussions']['nodes'][0]['notes']['nodes'].pluck('body')).to eq(
          ['First question', 'Follow-up reply']
        )
      end

      it 'supports cursor pagination with discussions_first and discussions_after', :aggregate_failures do
        first_page = service.execute(
          request: request,
          params: { arguments: params[:arguments].merge(discussions_first: 1) }
        )[:structuredContent]['discussions']

        expect(first_page['nodes'].size).to eq(1)
        expect(first_page['pageInfo']['hasNextPage']).to be(true)

        second_page = service.execute(
          request: request,
          params: {
            arguments: params[:arguments].merge(
              discussions_first: 1,
              discussions_after: first_page['pageInfo']['endCursor']
            )
          }
        )[:structuredContent]['discussions']

        expect(second_page['nodes'].size).to eq(1)
        expect(second_page['pageInfo']['hasNextPage']).to be(false)
        expect(second_page['nodes'].dig(0, 'notes', 'nodes', 0, 'body')).to eq('Second thread')
      end
    end

    context 'when include contains an unsupported value' do
      let(:params) { { arguments: arguments.merge(include: ['notes']) } }

      it 'rejects the call without running the tool', :aggregate_failures do
        expect(Mcp::Tools::Wikis::GetWikiPageTool).not_to receive(:new)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Validation error', 'include')
      end
    end

    context 'when discussions_first is above the maximum' do
      let(:params) { { arguments: arguments.merge(include: ['discussions'], discussions_first: 101) } }

      it 'rejects the call without running the tool', :aggregate_failures do
        expect(Mcp::Tools::Wikis::GetWikiPageTool).not_to receive(:new)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Validation error', 'discussions_first')
      end
    end

    context 'when limit is above the maximum' do
      let(:params) { { arguments: arguments.merge(limit: 2001) } }

      it 'rejects the call without running the tool', :aggregate_failures do
        expect(Mcp::Tools::Wikis::GetWikiPageTool).not_to receive(:new)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Validation error', 'limit')
      end
    end

    context 'when current_user is not set' do
      before do
        service.set_cred(current_user: nil)
      end

      it 'returns an error response', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('current_user is not set')
      end
    end

    it_behaves_like 'an MCP tool that avoids N+1 queries' do
      let_it_be(:n_plus_one_project, freeze: false) { create(:project, :public) }
      let_it_be(:n_plus_one_meta, freeze: false) do
        create(:wiki_page_meta, :for_wiki_page, container: n_plus_one_project)
      end

      let(:arguments) do
        {
          slug: n_plus_one_meta.canonical_slug,
          project_id: n_plus_one_project.full_path,
          include: ['discussions']
        }
      end

      before_all do
        n_plus_one_project.add_developer(user)
        create_discussion_thread
      end

      def create_additional_records
        create_discussion_thread
      end

      def create_discussion_thread
        noteable = WikiPage::Meta.find(n_plus_one_meta.id)
        first_note = create(
          :discussion_note_on_wiki_page,
          noteable: noteable,
          project: n_plus_one_project,
          author: create(:user),
          skip_touch_noteable: true
        )
        create(
          :discussion_note_on_wiki_page,
          in_reply_to: first_note,
          author: create(:user),
          skip_touch_noteable: true
        )
      end
    end
  end

  describe '#governed_containers' do
    it 'governs by the project named with project_id' do
      expect(service.governed_containers(arguments.with_indifferent_access).containers).to contain_exactly(project)
    end
  end
end
