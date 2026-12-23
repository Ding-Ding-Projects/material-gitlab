# frozen_string_literal: true

module Resolvers
  module Ai
    module DuoWorkflows
      class WorkflowsResolver < BaseResolver
        include Gitlab::Graphql::Authorize::AuthorizeResource
        include ::ResolvesIds
        include LooksAhead
        include ::Gitlab::InternalEventsTracking

        type Types::Ai::DuoWorkflows::WorkflowType, null: false

        GROUP_MAX_OFFSET = 1_000
        GROUP_FILTER_WINDOW_DAYS = ::Ai::DuoWorkflows::WorkflowsFinder::SEARCH_RECENCY_WINDOW_DAYS

        argument :project_path, GraphQL::Types::ID,
          required: false,
          description: 'Full path of the project that contains the flows.'

        argument :project_id, Types::GlobalIDType[::Project],
          required: false,
          description: 'Global ID of the project that contains the flows.'

        argument :namespace_id, Types::GlobalIDType[::Namespace],
          required: false,
          experiment: { milestone: '19.8' },
          description: 'Global ID of the namespace the flows were created in without a project, ' \
            'for example a chat started from an epic. Flows of its projects and subgroups are not included. ' \
            'Not supported on a project.'

        validates mutually_exclusive: [:project_path, :project_id, :namespace_id]

        argument :merge_request_iid, GraphQL::Types::String,
          required: false,
          description: 'IID of a merge request to filter flows by. ' \
            'Requires `projectId` or `projectPath` outside a project.'

        argument :type, GraphQL::Types::String,
          required: false,
          description: 'Type of flow to filter by (for example, software_development or foundational_chat_agents).'

        argument :exclude_types, [GraphQL::Types::String],
          required: false,
          description: 'Types of flows to exclude (for example, ["software_development", "chat"]).'

        argument :exclude_source_types, [Types::Ai::DuoWorkflows::WorkflowSourceTypeEnum],
          required: false,
          experiment: { milestone: '19.5' },
          description: 'Source types to exclude. Sessions with no recorded source type are never excluded.'

        argument :exclude_created_interactive_cli_sessions, GraphQL::Types::Boolean,
          required: false,
          default_value: false,
          experiment: { milestone: '19.6' },
          description: 'Exclude `CREATED` sessions from the `DUO_CLI_INTERACTIVE` and `DUO_CLI_ACP` sources. ' \
            'Explicit `ids` and `workflowId` lookups bypass this filter.'

        argument :sort, Types::Ai::DuoWorkflows::WorkflowSortEnum,
          description: 'Sort flows by the criteria.',
          required: false,
          default_value: :created_desc

        argument :environment, Types::Ai::DuoWorkflows::WorkflowEnvironmentEnum,
          description: 'Environment, for example, IDE or web.',
          required: false

        argument :workflow_id, Types::GlobalIDType[::Ai::DuoWorkflows::Workflow],
          required: false,
          description: 'Flow ID to filter by.'

        argument :ids, [Types::GlobalIDType[::Ai::DuoWorkflows::Workflow]],
          required: false,
          description: 'Filter flows by a list of IDs.'

        argument :search, GraphQL::Types::String,
          required: false,
          description: 'Flow title or goal to search for. ' \
            'Words shorter than 3 characters are ignored and at most 10 words are matched. If every ' \
            'word is shorter than 3 characters, the whole term must match the title or goal exactly. ' \
            'Searches also only match sessions created in the last 30 days, unless the search is only ' \
            'session IDs.'

        argument :status_group, Types::Ai::DuoWorkflows::WorkflowStatusGroupEnum,
          required: false,
          description: 'Status group to filter flow sessions by.'

        argument :statuses, [Types::Ai::DuoWorkflows::WorkflowStatusEnum],
          required: false,
          description: 'Exact statuses to filter flow sessions by. Cannot be combined with statusGroup.'

        argument :updated_after, GraphQL::Types::ISO8601DateTime,
          required: false,
          description: 'Filters flows updated after a given date.'

        argument :work_item_iid, GraphQL::Types::String,
          required: false,
          description: 'IID of a work item to filter flows by. Outside a project, requires `projectId` or ' \
            '`projectPath`, or `namespaceId` for a work item of the namespace itself, such as an epic.'

        validates mutually_exclusive: [:status_group, :statuses]

        before_connection_authorization do |workflows, current_user|
          ::Ai::DuoWorkflows::WorkflowPolicyPreloader.new(workflows, current_user).execute
          preload_work_item_owners(workflows)
        end

        # @note A project namespace and a group are different classes, so one nested preload cannot
        #   load the owner `workItem.webUrl` needs for both.
        def self.preload_work_item_owners(workflows)
          namespaces = workflows
            .select { |workflow| workflow.association(:work_item).loaded? }
            .filter_map { |workflow| workflow.work_item&.namespace }
          project_namespaces, groups = namespaces.partition { |namespace| namespace.is_a?(::Namespaces::ProjectNamespace) }

          ActiveRecord::Associations::Preloader.new(
            records: project_namespaces,
            associations: { project: { namespace: :route } }
          ).call
          ActiveRecord::Associations::Preloader.new(records: groups, associations: :route).call
        end

        def resolve_with_lookahead(**args)
          return [] unless current_user
          return [] if object.is_a?(::Group) && ::Feature.disabled?(:dap_group_sessions_page, object.root_ancestor)

          # Return empty array if type and exclude filters conflict
          return [] if conflicting_type_filters?(args)

          validate_namespace_filter!(args)
          validate_group_sort!(args[:sort])
          validate_group_type_sort!(args)
          validate_iid_filter!(args, :work_item_iid, 'workItemIid', namespace: true)
          validate_iid_filter!(args, :merge_request_iid, 'mergeRequestIid')

          return resolve_single_workflow(args[:workflow_id]) if args[:workflow_id].present?

          # Treat ids: null as an omitted filter, but keep ids: [] as an explicit lookup.
          ids_arg = args.delete(:ids)
          args[:ids] = resolve_ids(ids_arg) if ids_arg

          finder = ::Ai::DuoWorkflows::WorkflowsFinder.new(
            source: object,
            current_user: current_user,
            project_path: args[:project_path],
            project_id: args[:project_id]&.model_id,
            namespace_id: args[:namespace_id]&.model_id,
            merge_request_iid: args[:merge_request_iid],
            type: args[:type],
            exclude_types: args[:exclude_types],
            exclude_source_types: args[:exclude_source_types],
            exclude_created_interactive_cli_sessions: args[:exclude_created_interactive_cli_sessions] && !args[:ids],
            environment: args[:environment],
            sort: args[:sort],
            search: args[:search],
            guard_search: true,
            status_group: args[:status_group],
            statuses: args[:statuses],
            updated_after: args[:updated_after],
            work_item_iid: args[:work_item_iid],
            ids: args[:ids],
            limit: group_page_row_limit,
            **group_filter_window(args)
          )

          handle_session_search!(args, finder) if args[:search].present?

          offset_pagination(apply_lookahead(finder.results.with_preloaded_associations))
        end

        private

        # URL helpers build `namespace_id` from `project.namespace.full_path`. The work item
        # and merge request policies reuse the ProjectPolicy cached for the workflow's project,
        # so `project_feature` goes on that instance. Group-level session URLs use the root
        # group's route, which `WorkflowPolicyPreloader` batches, so only `project` is listed
        # for `web_url` / `web_path`.
        def preloads
          {
            project: { project: [:route, { namespace: :route }] },
            web_url: [{ project: [:route, { namespace: :route }] }],
            web_path: [{ project: [:route, { namespace: :route }] }],
            work_item: [
              { work_item: [:author, :namespace, { project: [:project_namespace, { namespace: :route }] }] },
              { project: :project_feature }
            ],
            merge_request: [
              { merge_request: [:author, { target_project: [:project_namespace, { namespace: :route }] }] },
              { project: :project_feature }
            ]
          }
        end

        def validate_namespace_filter!(args)
          return unless object.is_a?(::Project) && args[:namespace_id]

          raise Gitlab::Graphql::Errors::ArgumentError, 'namespaceId is not supported on a project.'
        end

        def validate_group_sort!(sort)
          return unless object.is_a?(::Group) && sort.to_s.start_with?('status_')

          raise Gitlab::Graphql::Errors::ArgumentError, 'Sorting by status is not supported for groups.'
        end

        def validate_group_type_sort!(args)
          return unless object.is_a?(::Group) && group_type_filter?(args)
          return if args[:sort].to_s.start_with?('updated_') || group_filter_bounded?(args)

          raise Gitlab::Graphql::Errors::ArgumentError, 'Filtering by type requires an UPDATED sort for groups.'
        end

        def group_filter_bounded?(args)
          args[:ids] || args[:project_id].present? || args[:project_path].present?
        end

        def group_type_filter?(args)
          args[:type].present? && args[:type] != ::Ai::DuoWorkflows::WorkflowsFinder::NON_FOUNDATIONAL_CHAT_AGENTS_TYPE
        end

        def group_filter_window(args)
          return {} unless object.is_a?(::Group) && args[:ids].nil?
          return {} if args[:project_id].present? || args[:project_path].present?

          updated_sort = args[:sort].to_s.start_with?('updated_')
          return {} unless row_by_row_group_filter?(args, updated_sort)

          window_start = GROUP_FILTER_WINDOW_DAYS.days.ago
          return { created_after: window_start } unless updated_sort

          { updated_after: [args[:updated_after], window_start].compact.max }
        end

        def row_by_row_group_filter?(args, updated_sort)
          group_type_filter?(args) ||
            args[:exclude_types].present? || args[:exclude_source_types].present? || args[:environment].present? ||
            (args[:updated_after].present? && !updated_sort) || (updated_sort && search_text?(args[:search]))
        end

        def search_text?(search)
          search.to_s.gsub(::Ai::DuoWorkflows::WorkflowsFinder::SEARCH_IDS_SANITIZER_PATTERN, '').strip.present?
        end

        def group_page_row_limit
          return unless object.is_a?(::Group)

          arguments = context[:current_arguments] || {}
          if arguments[:last] && !arguments[:before]
            raise Gitlab::Graphql::Errors::ArgumentError, '`last` requires `before` for groups.'
          end

          offset = decode_offset_cursor(arguments[:before] || arguments[:after])
          if offset > GROUP_MAX_OFFSET
            raise Gitlab::Graphql::Errors::ArgumentError,
              "Pages can start at most #{GROUP_MAX_OFFSET} sessions in for groups."
          end

          return offset if arguments[:before]

          max_page_size = field.max_page_size || context.schema.default_max_page_size # rubocop:disable Graphql/Descriptions -- false positive on `field`
          page_size = (arguments[:first] || max_page_size).clamp(0, max_page_size)

          offset + page_size + 1
        end

        def decode_offset_cursor(cursor)
          return 0 if cursor.blank?

          [Integer(context.schema.cursor_encoder.decode(cursor, nonce: true), 10), 0].max
        rescue ArgumentError, TypeError
          raise Gitlab::Graphql::Errors::ArgumentError, 'Invalid pagination cursor'
        end

        # IIDs are only unique within a project, so outside a project page one must be given.
        def validate_iid_filter!(args, key, name, namespace: false)
          iid = args[key]
          return if iid.blank?

          raise Gitlab::Graphql::Errors::ArgumentError, "#{name} must be a number." unless iid.match?(/\A\d+\z/)

          return if object.is_a?(::Project) || args[:project_id] || args[:project_path].present?
          return if namespace && args[:namespace_id]

          containers = namespace ? 'projectId, projectPath or namespaceId' : 'projectId or projectPath'
          raise Gitlab::Graphql::Errors::ArgumentError, "#{name} requires #{containers}."
        end

        def conflicting_type_filters?(args)
          exclude_types = args[:exclude_types] || []
          return false unless args[:type].present? && exclude_types.present?

          exclude_types.include?(args[:type])
        end

        # Fires an internal event and a structured log line for every session search.
        # Logs word count and scope so we can measure usage without capturing the
        # raw search term (which may contain sensitive goal text).
        def track_session_search(search, project, group)
          scope =
            if project
              'project'
            elsif group
              'group'
            else
              'user'
            end

          word_count = ::Ai::DuoWorkflows::WorkflowsFinder.search_term_count(search)

          track_internal_event(
            'search_duo_workflow_sessions',
            user: current_user,
            project: project,
            namespace: project&.namespace || group,
            additional_properties: {
              label: scope,
              value: word_count
            }
          )

          Gitlab::AppLogger.info(
            message: 'duo_workflow_session_search',
            Labkit::Fields::GL_USER_ID => current_user.id,
            Labkit::Fields::GL_PROJECT_ID => project&.id,
            scope: scope,
            word_count: word_count,
            char_count: search.length
          )
        end

        # Throttles project-scoped search requests.
        # `project` is nil for searches that are not scoped to a project, so no project-level limit applies.
        def check_project_search_rate_limit!(project)
          return unless project

          if ::Gitlab::ApplicationRateLimiter.throttled?(:duo_workflow_project_search,
            scope: { user: current_user, project: project })
            raise_resource_not_available_error!('Too many search requests. Please wait before searching again.')
          end
        end

        def check_group_search_rate_limit!(group)
          return unless group

          if ::Gitlab::ApplicationRateLimiter.throttled?(:duo_workflow_group_search,
            scope: { user: current_user, group: group })
            raise_resource_not_available_error!('Too many search requests. Please wait before searching again.')
          end
        end

        # The finder returns no sessions for a project or group the user cannot use, so skip throttling and tracking.
        # Reuses the finder's project so a project-scoped search looks it up once.
        def handle_session_search!(args, finder)
          project = object.is_a?(::Project) ? object : finder.scoped_project
          project_scoped = object.is_a?(::Project) || args[:project_id].present? || args[:project_path].present?
          return if project_scoped && !Ability.allowed?(current_user, :duo_workflow, project)

          group = object if object.is_a?(::Group) && !project_scoped
          return if group && !Ability.allowed?(current_user, :duo_workflow, group)

          check_project_search_rate_limit!(project)
          check_group_search_rate_limit!(group)
          track_session_search(args[:search], project, group)
        end

        def resolve_single_workflow(workflow_id)
          read_from_caught_up_replica

          Gitlab::Graphql::Lazy.with_value(find_object(id: workflow_id)) do |workflow|
            if workflow.nil? || !Ability.allowed?(current_user, :read_duo_workflow, workflow)
              if ::Gitlab::ApplicationRateLimiter.throttled?(:duo_workflow_unauthorized_access,
                scope: { user: current_user, duo_workflow: workflow_id.model_id })
                raise_resource_not_available_error!('Too many requests.')
              end

              raise_resource_not_available_error!(
                'Workflow not found',
                { code: ::Gitlab::Graphql::Ai::ErrorCodes::WORKFLOW_NOT_FOUND }
              )
            else
              ::Ai::DuoWorkflows::Workflow.id_in([workflow.id])
            end
          end
        end

        def find_object(id:)
          GitlabSchema.find_by_gid(id)
        end

        # @note Token-authenticated GraphQL requests skip the write location that REST status changes record,
        #   so Duo Workflow Service could otherwise read a stale status from a lagging replica.
        def read_from_caught_up_replica
          ::Ai::DuoWorkflows::Workflow.sticking.find_caught_up_replica(:user, current_user.id)
        end
      end
    end
  end
end
