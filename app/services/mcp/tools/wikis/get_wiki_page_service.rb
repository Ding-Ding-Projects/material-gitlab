# frozen_string_literal: true

module Mcp
  module Tools
    module Wikis
      class GetWikiPageService < Base::GraphqlService
        MAX_LIMIT = ::Mcp::Tools::Concerns::LineWindow::MAX_LIMIT

        register_version VERSIONS[:v0_1_0], {
          toolset: :wikis,
          human_description: 'Get a wiki page and its content from a GitLab project or group.',
          description: 'Get a wiki page, including its content and user_notes_count, from a GitLab project or ' \
            'group. Identify the container with exactly one of project_id or group_id. Pass include: ' \
            '["discussions"] to return comment threads with paginated cursor navigation (up to 100 notes per ' \
            'thread, without byte truncation). For large pages, use offset and limit to read content in 32 KiB ' \
            'windows; when content is partial, system_instruction gives the next offset.',
          annotations: {
            title: 'Get wiki page',
            readOnlyHint: true,
            idempotentHint: true,
            openWorldHint: false
          },
          input_schema: {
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
                description: "Maximum number of lines to return. The maximum is #{MAX_LIMIT}.",
                minimum: 1,
                maximum: MAX_LIMIT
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
          }
        }

        protected

        def graphql_tool_class
          Mcp::Tools::Wikis::GetWikiPageTool
        end

        def perform_v0_1_0(arguments)
          execute_graphql_tool(arguments)
        end
      end
    end
  end
end
