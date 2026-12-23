# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::Transfer::UserTodosService, :aggregate_failures, feature_category: :organization do
  let_it_be(:old_organization) { create(:organization) }
  let_it_be(:new_organization) { create(:organization) }
  let_it_be(:user1) { create(:user, organization: new_organization) }
  let_it_be(:user2) { create(:user, organization: new_organization) }
  let_it_be(:other_user) { create(:user, organization: old_organization) }
  let_it_be(:project) { create(:project) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:old_support_bot) { Users::Internal.in_organization(old_organization).support_bot }
  let_it_be(:new_support_bot) { Users::Internal.in_organization(new_organization).support_bot }

  let(:user_ids) { [user1.id, user2.id] }
  let(:service) do
    described_class.new(user_ids: user_ids, old_organization: old_organization, new_organization: new_organization)
  end

  def create_todo(state: :pending, **attrs)
    create(:todo, state, target: issue, project: project, **attrs)
  end

  def create_parentless_todo(user:, state: :pending)
    key = create(:key, user: user)
    todo = create(:todo, state, user: user, author: user, target: key, action: Todo::SSH_KEY_EXPIRED, project: nil)
    todo.update_column(:organization_id, old_organization.id)
    todo
  end

  describe '#execute' do
    subject(:execute) { service.execute }

    context 'with todos authored by the old organization bots' do
      let_it_be_with_refind(:todos) do
        [
          create(:todo, user: user1, author: old_support_bot, target: issue, project: project),
          create(:todo, :done, user: user1, author: old_support_bot, target: issue, project: project),
          create(:todo, :done, user: user2, author: old_support_bot, target: issue, project: project)
        ]
      end

      let_it_be_with_refind(:other_user_todo) do
        create(:todo, user: other_user, author: old_support_bot, target: issue, project: project)
      end

      let_it_be_with_refind(:human_authored_todo) do
        create(:todo, user: user1, author: other_user, target: issue, project: project)
      end

      it 're-points the authors to the new organization bots and returns the counts' do
        result = execute

        expect(todos.map { |todo| todo.reload.author_id }).to all(eq(new_support_bot.id))
        expect(other_user_todo.reload.author_id).to eq(old_support_bot.id)
        expect(human_authored_todo.reload.author_id).to eq(other_user.id)
        expect(result).to be_success
        expect(result.payload).to eq(todos_count: 4, authors_remapped_count: 3, cursor: nil)
      end

      context 'when the batch size is 1' do
        include_context 'with transfer batch size of 1'

        it 'moves pending and done todos across batches' do
          execute

          expect(todos.map { |todo| todo.reload.author_id }).to all(eq(new_support_bot.id))
        end

        it 'updates todos by id' do
          recorder = ActiveRecord::QueryRecorder.new { execute }
          todo_updates = recorder.log.select { |query| query.start_with?('UPDATE "todos"') }

          expect(todo_updates).to be_present
          expect(todo_updates).to all(match(/WHERE "todos"\."id" (=|IN)/))
        end
      end

      context 'when stopping and resuming from a cursor' do
        include_context 'with transfer batch size of 1'

        let(:pending_todo) { todos.first }
        let(:runtime_limiter) { instance_double(Gitlab::Metrics::RuntimeLimiter, over_time?: true) }

        def build_service(**options)
          described_class.new(
            user_ids: user_ids, old_organization: old_organization, new_organization: new_organization, **options
          )
        end

        it 'stops after the first batch and returns a cursor that resumes the walk' do
          stopped = build_service(runtime_limiter: runtime_limiter).execute

          expect(stopped.payload).to include(todos_count: 1, cursor: { 'state' => 'pending', 'id' => pending_todo.id })
          expect(pending_todo.reload.author_id).to eq(new_support_bot.id)
          expect(todos.drop(1).map { |todo| todo.reload.author_id }).to all(eq(old_support_bot.id))

          resumed = build_service(cursor: stopped.payload[:cursor]).execute

          expect(resumed.payload[:cursor]).to be_nil
          expect(todos.map { |todo| todo.reload.author_id }).to all(eq(new_support_bot.id))
        end

        it 'skips the pending walk when the cursor is in the done walk' do
          build_service(cursor: { 'state' => 'done', 'id' => 0 }).execute

          expect(pending_todo.reload.author_id).to eq(old_support_bot.id)
          expect(todos.drop(1).map { |todo| todo.reload.author_id }).to all(eq(new_support_bot.id))
        end
      end

      it 'leaves the todos of users outside the new organization untouched' do
        outsider = create(:user, organization: old_organization)
        outsider_todo = create_parentless_todo(user: outsider)

        described_class.new(
          user_ids: user_ids + [outsider.id], old_organization: old_organization, new_organization: new_organization
        ).execute

        expect(outsider_todo.reload.organization_id).to eq(old_organization.id)
      end

      it 'is idempotent' do
        execute

        rerun = described_class.new(
          user_ids: user_ids, old_organization: old_organization, new_organization: new_organization
        ).execute

        expect(rerun).to be_success
        expect(rerun.payload[:authors_remapped_count]).to eq(0)
        expect(todos.map { |todo| todo.reload.author_id }).to all(eq(new_support_bot.id))
      end
    end

    context 'with an empty bot map' do
      before do
        stub_const('Organizations::Transfer::UsersService::ORGANIZATION_BOT_TYPES', [])
      end

      it 'moves the organization_id and does not remap authors' do
        parentless_todo = create_parentless_todo(user: user1)
        bot_todo = create_todo(user: user1, author: old_support_bot)

        result = execute

        expect(parentless_todo.reload.organization_id).to eq(new_organization.id)
        expect(bot_todo.reload.author_id).to eq(old_support_bot.id)
        expect(result.payload[:authors_remapped_count]).to eq(0)
      end
    end

    context 'with todos without a project or group' do
      let_it_be_with_refind(:pending_todo) { create_parentless_todo(user: user1) }
      let_it_be_with_refind(:done_todo) { create_parentless_todo(user: user2, state: :done) }
      let_it_be_with_refind(:other_user_todo) { create_parentless_todo(user: other_user) }
      let_it_be_with_refind(:project_todo) { create_todo(user: user1, author: other_user) }

      it 'moves the todos of the given users that are still in the old organization' do
        execute

        expect(pending_todo.reload.organization_id).to eq(new_organization.id)
        expect(done_todo.reload.organization_id).to eq(new_organization.id)
        expect(other_user_todo.reload.organization_id).to eq(old_organization.id)
        expect(project_todo.reload.organization_id).to be_nil
      end
    end

    it 'runs every todo statement outside of a transaction' do
      create_parentless_todo(user: user1)
      create_todo(user: user1, author: old_support_bot)

      # Specs run inside a transaction, so compare against the test's own transaction depth.
      baseline = Todo.connection.open_transactions
      depths = []
      callback = ->(*, payload) do
        depths << Todo.connection.open_transactions if payload[:sql].start_with?('UPDATE "todos"')
      end

      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { execute }

      expect(depths).to be_present
      expect(depths).to all(eq(baseline))
    end
  end
end
