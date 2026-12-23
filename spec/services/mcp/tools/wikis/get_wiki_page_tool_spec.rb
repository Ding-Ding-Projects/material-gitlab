# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::GetWikiPageTool, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:project, freeze: false) { create(:project, :public) }
  let_it_be(:wiki_page_meta) { create(:wiki_page_meta, :for_wiki_page, container: project) }

  let(:params) { { slug: wiki_page_meta.canonical_slug, project_id: project.full_path } }

  subject(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  before_all do
    project.add_developer(user)
    group.add_developer(user)
  end

  describe 'versioning' do
    it 'registers version 0.1.0' do
      expect(tool.version).to eq(Mcp::Tools::Concerns::Constants::VERSIONS[:v0_1_0])
    end

    it 'reads the wikiPage root field' do
      expect(tool.operation_name).to eq('wikiPage')
    end
  end

  describe '#build_variables' do
    it 'resolves the project, slug, and defaults includeDiscussions to false', :aggregate_failures do
      variables = tool.build_variables

      expect(variables[:slug]).to eq(wiki_page_meta.canonical_slug)
      expect(variables[:projectId]).to eq(project.to_global_id.to_s)
      expect(variables[:includeDiscussions]).to be(false)
      expect(variables).not_to have_key(:namespaceId)
      expect(variables).not_to have_key(:discussionsFirst)
      expect(variables).not_to have_key(:discussionsAfter)
    end

    context 'when include contains discussions' do
      let(:params) { super().merge(include: ['discussions']) }

      it 'enables discussions with the default page size', :aggregate_failures do
        variables = tool.build_variables

        expect(variables[:includeDiscussions]).to be(true)
        expect(variables[:discussionsFirst]).to eq(Mcp::Tools::Concerns::CursorPagination::DEFAULT_PAGE_SIZE)
        expect(variables).not_to have_key(:discussionsAfter)
      end

      context 'with pagination parameters' do
        let(:params) { super().merge(discussions_first: 5, discussions_after: 'cursor-1') }

        it 'forwards discussions_first and discussions_after', :aggregate_failures do
          variables = tool.build_variables

          expect(variables[:includeDiscussions]).to be(true)
          expect(variables[:discussionsFirst]).to eq(5)
          expect(variables[:discussionsAfter]).to eq('cursor-1')
        end
      end
    end

    context 'when group_id is provided' do
      let(:params) { { slug: 'home', group_id: group.full_path } }

      it 'resolves the group', :aggregate_failures do
        variables = tool.build_variables

        expect(variables[:namespaceId]).to eq(group.to_global_id.to_s)
        expect(variables).not_to have_key(:projectId)
      end
    end

    context 'when neither project_id nor group_id is provided' do
      let(:params) { { slug: 'home' } }

      it 'raises an ArgumentError' do
        expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
      end
    end

    context 'when both project_id and group_id are provided' do
      let(:params) { { slug: 'home', project_id: project.full_path, group_id: group.full_path } }

      it 'raises an ArgumentError rather than silently picking one' do
        expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
      end
    end
  end

  describe '#group_wikis_supported?' do
    it 'is disabled in FOSS' do
      # EE replaces this method entirely rather than calling super, so walk
      # past the override to exercise the FOSS definition.
      method = described_class.instance_method(:group_wikis_supported?)
      method = method.super_method until method.owner == described_class

      expect(method.bind_call(tool)).to be(false)
    end
  end

  describe '#process_result' do
    def process(result)
      allow(GitlabSchema).to receive(:execute).and_return(result)
      tool.execute
    end

    context 'when the wiki page is found' do
      let(:result) do
        {
          'data' => {
            'wikiPage' => {
              'id' => 'gid://gitlab/WikiPage::Meta/1',
              'title' => 'Home',
              'slug' => 'home',
              'content' => 'Welcome',
              'webUrl' => 'http://localhost/group/project/-/wikis/home',
              'userNotesCount' => 3
            }
          }
        }
      end

      it 'returns the page fields and user_notes_count without id or discussions', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(false)
        expect(processed[:structuredContent]).to eq(
          'title' => 'Home',
          'slug' => 'home',
          'webUrl' => 'http://localhost/group/project/-/wikis/home',
          'content' => 'Welcome',
          'user_notes_count' => 3,
          'metadata' => {
            'total_lines' => 1,
            'returned_lines' => { 'start' => 1, 'end' => 1 },
            'truncated' => false,
            'size_bytes' => 7
          }
        )
        expect(Gitlab::Json::SafeParser.parse(processed[:content].first[:text])).to eq(processed[:structuredContent])
      end

      context 'when include contains discussions' do
        let(:params) { super().merge(include: ['discussions']) }
        let(:discussions_payload) do
          {
            'pageInfo' => { 'hasNextPage' => false, 'endCursor' => nil },
            'nodes' => [
              {
                'id' => 'gid://gitlab/Discussion/1',
                'resolvable' => true,
                'resolved' => false,
                'notes' => {
                  'pageInfo' => { 'hasNextPage' => false },
                  'nodes' => [
                    {
                      'id' => 'gid://gitlab/DiscussionNote/10',
                      'body' => 'Looks good',
                      'internal' => false,
                      'createdAt' => '2026-12-10T00:00:00Z',
                      'updatedAt' => '2026-12-10T00:00:00Z',
                      'author' => { 'id' => 'gid://gitlab/User/1', 'username' => user.username }
                    }
                  ]
                }
              }
            ]
          }
        end

        before do
          result['data']['wikiPage']['discussions'] = discussions_payload
        end

        it 'includes discussions alongside user_notes_count', :aggregate_failures do
          processed = process(result)

          expect(processed[:isError]).to be(false)
          expect(processed[:structuredContent]).to include(
            'user_notes_count' => 3,
            'discussions' => discussions_payload
          )
        end

        context 'when a discussion comment exceeds MAX_WINDOW_BYTES' do
          let(:max_bytes) { Mcp::Tools::Concerns::LineWindow::MAX_WINDOW_BYTES }
          let(:long_comment) { 'x' * (max_bytes + 100) }
          let(:long_page_content) { "#{'a' * 100}\n" * 400 }

          before do
            result['data']['wikiPage']['content'] = long_page_content
            discussions_payload['nodes'][0]['notes']['nodes'][0]['body'] = long_comment
          end

          it 'windows page content without truncating discussion comments', :aggregate_failures do
            processed = process(result)

            expect(processed[:isError]).to be(false)
            expect(processed[:structuredContent]['content'].bytesize).to be <= max_bytes
            expect(processed[:structuredContent]['metadata']['truncated']).to be(true)
            expect(
              processed[:structuredContent].dig('discussions', 'nodes', 0, 'notes', 'nodes', 0, 'body')
            ).to eq(long_comment)
          end
        end
      end

      context 'when the page is larger than one window' do
        let(:content) { Array.new(5) { |index| "line #{index}\n" }.join }
        let(:params) { super().merge(limit: 2) }

        before do
          result['data']['wikiPage']['content'] = content
        end

        it 'returns the first window and how to fetch the next one', :aggregate_failures do
          payload = process(result)[:structuredContent]

          expect(payload['content']).to eq("line 0\nline 1\n")
          expect(payload['metadata']).to include(
            'total_lines' => 5, 'returned_lines' => { 'start' => 1, 'end' => 2 }, 'truncated' => true
          )
          expect(payload['system_instruction']).to eq(
            'Content truncated. Remaining lines: 3. To view more, call again with {"offset": 2, "limit": 2}.'
          )
        end
      end
    end

    context 'when the wiki page is not found' do
      let(:result) { { 'data' => { 'wikiPage' => nil } } }

      it 'returns an actionable not-found message', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(true)
        expect(processed[:content].first[:text]).to include(
          "Wiki page '#{wiki_page_meta.canonical_slug}' not found"
        )
      end
    end

    context 'when result contains errors' do
      let(:result) { { 'errors' => ['Some error occurred'] } }

      it 'returns error response', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(true)
        expect(processed[:content].first[:text]).to eq('Some error occurred')
      end
    end
  end

  describe 'integration' do
    it 'executes the query as the current user with the resolved variables' do
      allow(GitlabSchema).to receive(:execute).and_call_original

      tool.execute

      expect(GitlabSchema).to have_received(:execute).with(
        anything,
        variables: hash_including(slug: wiki_page_meta.canonical_slug, projectId: project.to_global_id.to_s),
        context: hash_including(current_user: user)
      )
    end

    it 'returns the wiki page content and user_notes_count without discussions', :aggregate_failures do
      result = tool.execute

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to include(
        'title' => wiki_page_meta.title,
        'content' => wiki_page_meta.wiki_page.content,
        'user_notes_count' => 0
      )
      expect(result[:structuredContent]).not_to have_key('discussions')
    end

    context 'when the wiki page has discussions' do
      let_it_be(:other_user) { create(:user, developer_of: project) }
      let_it_be(:discussed_meta, freeze: false) { create(:wiki_page_meta, :for_wiki_page, container: project) }
      let_it_be(:first_note) do
        create(
          :discussion_note_on_wiki_page,
          noteable: discussed_meta,
          project: project,
          author: user,
          note: 'Open question on setup'
        )
      end

      let_it_be(:reply_note) do
        create(
          :discussion_note_on_wiki_page,
          in_reply_to: first_note,
          author: other_user,
          note: 'Answered in detail'
        )
      end

      let_it_be(:second_note) do
        create(
          :discussion_note_on_wiki_page,
          noteable: discussed_meta,
          project: project,
          author: other_user,
          note: 'Second discussion thread'
        )
      end

      let(:params) do
        { slug: discussed_meta.canonical_slug, project_id: project.full_path, include: ['discussions'] }
      end

      it 'returns comment threads, replies, authors, and pagination metadata', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(false)
        payload = result[:structuredContent]
        expect(payload['user_notes_count']).to eq(3)

        discussions = payload['discussions']
        expect(discussions['pageInfo']).to include('hasNextPage' => false)
        expect(discussions['nodes'].size).to eq(2)
        expect(discussions['nodes'][0]).to include('resolvable' => true, 'resolved' => false)
        expect(discussions['nodes'][0]['id']).to be_present
        expect(discussions['nodes'][0]['notes']['pageInfo']).to eq('hasNextPage' => false)
        expect(discussions['nodes'][0]['notes']['nodes']).to match([
          hash_including(
            'id' => first_note.to_global_id.to_s,
            'body' => 'Open question on setup',
            'internal' => false,
            'createdAt' => first_note.created_at.iso8601,
            'updatedAt' => first_note.updated_at.iso8601,
            'author' => { 'id' => user.to_global_id.to_s, 'username' => user.username }
          ),
          hash_including(
            'id' => reply_note.to_global_id.to_s,
            'body' => 'Answered in detail',
            'internal' => false,
            'createdAt' => reply_note.created_at.iso8601,
            'updatedAt' => reply_note.updated_at.iso8601,
            'author' => { 'id' => other_user.to_global_id.to_s, 'username' => other_user.username }
          )
        ])
      end

      context 'when paginating discussions' do
        let(:params) { super().merge(discussions_first: 1) }

        it 'fetches subsequent threads using discussions_after', :aggregate_failures do
          first_result = tool.execute[:structuredContent]['discussions']

          expect(first_result['nodes'].size).to eq(1)
          expect(first_result['pageInfo']['hasNextPage']).to be(true)

          next_tool = described_class.new(
            current_user: user,
            params: params.merge(discussions_after: first_result['pageInfo']['endCursor']),
            access_token: nil
          )
          second_result = next_tool.execute[:structuredContent]['discussions']

          expect(second_result['nodes'].size).to eq(1)
          expect(second_result['pageInfo']['hasNextPage']).to be(false)
          expect(second_result['nodes'].dig(0, 'notes', 'nodes', 0, 'body')).to eq('Second discussion thread')
        end
      end
    end

    context 'when the wiki page has an internal discussion' do
      let_it_be(:guest_user) { create(:user, guest_of: project) }
      let_it_be(:internal_wiki_meta, freeze: false) { create(:wiki_page_meta, :for_wiki_page, container: project) }
      let_it_be(:public_note) do
        create(
          :discussion_note_on_wiki_page,
          noteable: internal_wiki_meta,
          project: project,
          author: user,
          note: 'Public note'
        )
      end

      let_it_be(:internal_note) do
        create(
          :discussion_note_on_wiki_page,
          :confidential,
          noteable: internal_wiki_meta,
          project: project,
          author: user,
          note: 'Internal maintainer note'
        )
      end

      let(:params) do
        { slug: internal_wiki_meta.canonical_slug, project_id: project.full_path, include: ['discussions'] }
      end

      it 'exposes internal notes to project developers', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(false)
        notes = result[:structuredContent]['discussions']['nodes'].flat_map { |d| d.dig('notes', 'nodes') }
        expect(notes).to contain_exactly(
          hash_including('body' => 'Public note', 'internal' => false),
          hash_including('body' => 'Internal maintainer note', 'internal' => true)
        )
      end

      it 'omits internal notes for users without read_internal_note permission', :aggregate_failures do
        guest_tool = described_class.new(current_user: guest_user, params: params, access_token: nil)
        result = guest_tool.execute

        expect(result[:isError]).to be(false)
        notes = result[:structuredContent]['discussions']['nodes'].flat_map { |d| d.dig('notes', 'nodes') }
        expect(notes).to contain_exactly(hash_including('body' => 'Public note', 'internal' => false))
      end
    end

    context 'when group wikis are not supported' do
      let(:params) { { slug: 'home', group_id: group.full_path } }

      before do
        allow(tool).to receive(:group_wikis_supported?).and_return(false)
      end

      it 'returns an unavailable message without executing a query', :aggregate_failures do
        expect(GitlabSchema).not_to receive(:execute)

        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to eq(
          'Group wikis are not available on this instance. Use project_id to read a project wiki.'
        )
        expect(::Mcp::Tools::Base::Response.error_reason(result)).to eq(:bad_request)
      end
    end
  end
end
