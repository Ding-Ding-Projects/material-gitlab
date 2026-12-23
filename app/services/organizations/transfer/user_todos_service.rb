# frozen_string_literal: true

module Organizations
  module Transfer
    # Moves the todos of users who have already moved to new_organization. It must run outside a
    # transaction, so each batch commits on its own: a large todo holder then does not keep row
    # locks on todos for the whole pass. A retry walks the ids again but only writes the rows still left.
    class UserTodosService
      include Gitlab::Utils::StrongMemoize
      include Organizations::Transfer::Concerns::OrganizationUpdater

      TODO_STATES = %w[pending done].freeze

      def initialize(user_ids:, old_organization:, new_organization:, cursor: nil, runtime_limiter: nil)
        @user_ids = user_ids
        @old_organization = old_organization
        @new_organization = new_organization
        @cursor = cursor
        @runtime_limiter = runtime_limiter
        @todos_count = 0
        @authors_remapped_count = 0
      end

      def execute
        next_cursor = update_todos

        ServiceResponse.success(
          payload: { todos_count: todos_count, authors_remapped_count: authors_remapped_count, cursor: next_cursor }
        )
      end

      private

      attr_reader :user_ids, :old_organization, :new_organization, :cursor, :runtime_limiter, :todos_count,
        :authors_remapped_count

      # @note Each state is walked once. A todo restored from done to pending after the pending walk
      #   has passed its ID is in neither walk, so it keeps the old organization's bot author and organization_id.
      def update_todos
        states = TODO_STATES.drop(TODO_STATES.index(cursor&.fetch('state')) || 0)

        next_cursor = nil

        states.each do |state|
          last_id = cursor['id'] if cursor && cursor['state'] == state

          each_todo_id_batch(state, last_id) do |todo_ids|
            update_todo_authors(todo_ids)
            update_organization_id_for(Todo) { |relation| relation.id_in(todo_ids) }

            @todos_count += todo_ids.size

            next unless runtime_limiter&.over_time?

            next_cursor = { 'state' => state, 'id' => todo_ids.last }
            break
          end

          break if next_cursor
        end

        next_cursor
      end

      def update_todo_authors(todo_ids)
        return if new_bot_id_by_old_bot_id.empty?

        new_author_id = Arel::Nodes::Case.new(Todo.arel_table[:author_id])
        new_bot_id_by_old_bot_id.each { |old_bot_id, new_bot_id| new_author_id.when(old_bot_id).then(new_bot_id) }

        @authors_remapped_count +=
          Todo.id_in(todo_ids).for_author(new_bot_id_by_old_bot_id.keys).update_all(author_id: new_author_id)
      end

      def new_bot_id_by_old_bot_id
        old_organization_bots.to_h { |user_type, old_bot| [old_bot.id, new_organization_bots[user_type].id] }
      end
      strong_memoize_attr :new_bot_id_by_old_bot_id

      # rubocop:disable CodeReuse/ActiveRecord -- Query specific to this service
      def old_organization_bots
        UsersService::ORGANIZATION_BOT_TYPES.index_with do |user_type|
          User.with_user_types(user_type).in_organization(old_organization).first
        end.compact
      end
      strong_memoize_attr :old_organization_bots

      def new_organization_bots
        # rubocop:disable GitlabSecurity/PublicSend -- Safe usage
        old_organization_bots.keys.index_with do |user_type|
          ::Users::Internal.in_organization(new_organization).public_send(user_type.to_sym)
        end
        # rubocop:enable GitlabSecurity/PublicSend
      end
      strong_memoize_attr :new_organization_bots

      def each_todo_id_batch(state, last_id)
        array_mapping_scope = ->(user_id_expression) do
          Todo.with_state(state).where(Todo.arel_table[:user_id].eq(user_id_expression))
        end

        Gitlab::Pagination::Keyset::Iterator.new(
          scope: Todo.with_state(state).select(:id).order(:id),
          cursor: last_id ? { 'id' => last_id } : {},
          in_operator_optimization_options: {
            array_scope: User.id_in(user_ids).in_organization(new_organization).select(:id),
            array_mapping_scope: array_mapping_scope
          }
        ).each_batch(of: ORGANIZATION_ID_UPDATE_BATCH_SIZE) { |todos| yield todos.map(&:id) }
      end
      # rubocop:enable CodeReuse/ActiveRecord
    end
  end
end
