# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::TransferUserTodosWorker, feature_category: :organization do
  let_it_be(:old_organization) { create(:organization) }
  let_it_be(:new_organization) { create(:organization) }
  let_it_be(:user) { create(:user, organization: new_organization) }
  let_it_be(:old_bot) { Users::Internal.in_organization(old_organization).support_bot }
  let_it_be(:new_bot) { Users::Internal.in_organization(new_organization).support_bot }
  let_it_be(:project) { create(:project) }
  let_it_be_with_refind(:todo) do
    create(:todo, user: user, author: old_bot, project: project, target: create(:issue, project: project))
  end

  let(:job_args) { [[user.id], old_organization.id, new_organization.id] }
  let(:worker) { described_class.new }

  describe '#perform' do
    subject(:perform) { worker.perform(*job_args) }

    it 'delegates to Organizations::Transfer::UserTodosService and logs the counts and duration' do
      expect_next_instance_of(
        Organizations::Transfer::UserTodosService,
        user_ids: [user.id],
        old_organization: old_organization,
        new_organization: new_organization,
        cursor: nil,
        runtime_limiter: an_instance_of(Gitlab::Metrics::RuntimeLimiter)
      ) do |service|
        expect(service).to receive(:execute).and_return(
          ServiceResponse.success(payload: { todos_count: 3, authors_remapped_count: 2, cursor: nil })
        )
      end

      expect(described_class).not_to receive(:perform_in)

      expect(worker).to receive(:log_extra_metadata_on_done).with(:todos_count, 3)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:authors_remapped_count, 2)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:duration_s, kind_of(Numeric))

      perform
    end

    context 'when the runtime limit is reached' do
      let(:cursor) { { 'state' => 'done', 'id' => 42 } }

      before do
        allow(Gitlab::Metrics::RuntimeLimiter).to receive(:new).with(described_class::MAX_RUNTIME)
          .and_return(instance_double(Gitlab::Metrics::RuntimeLimiter, over_time?: true))
      end

      it 're-enqueues itself with the cursor the service returns' do
        expect_next_instance_of(Organizations::Transfer::UserTodosService) do |service|
          expect(service).to receive(:execute).and_return(
            ServiceResponse.success(payload: { todos_count: 1, authors_remapped_count: 1, cursor: cursor })
          )
        end

        expect(described_class).to receive(:perform_in)
          .with(described_class::REQUEUE_DELAY, [user.id], old_organization.id, new_organization.id, cursor)

        perform
      end

      context 'with more todos than one batch' do
        include_context 'with transfer batch size of 1'

        let!(:second_todo) do
          create(:todo, user: user, author: old_bot, project: project, target: create(:issue, project: project))
        end

        it 'moves the next batch only in the re-enqueued job' do
          enqueued = []
          allow(described_class).to receive(:perform_in) { |_delay, *args| enqueued << args }

          perform

          expect(todo.reload.author_id).to eq(new_bot.id)
          expect(second_todo.reload.author_id).to eq(old_bot.id)
          expect(enqueued).to eq(
            [[[user.id], old_organization.id, new_organization.id, { 'state' => 'pending', 'id' => todo.id }]]
          )

          described_class.new.perform(*enqueued.shift)

          expect(second_todo.reload.author_id).to eq(new_bot.id)
        end
      end
    end

    context 'with a cursor' do
      let(:cursor) { { 'state' => 'done', 'id' => 0 } }
      let(:job_args) { [[user.id], old_organization.id, new_organization.id, cursor] }

      it 'passes the cursor to the service' do
        expect(Organizations::Transfer::UserTodosService).to receive(:new)
          .with(hash_including(cursor: cursor)).and_call_original

        perform
      end
    end

    shared_examples 'logs the error and does nothing' do
      it 'logs the error and returns without moving todos' do
        expect(Organizations::Transfer::UserTodosService).not_to receive(:new)
        expect(Sidekiq.logger).to receive(:error).with(
          hash_including(
            'message' => 'User todo transfer failed: organization not found',
            'old_organization_id' => anything,
            'new_organization_id' => anything,
            'user_ids' => [user.id]
          )
        )

        perform
      end
    end

    context 'when the old organization does not exist' do
      let(:job_args) { [[user.id], non_existing_record_id, new_organization.id] }

      it_behaves_like 'logs the error and does nothing'
    end

    context 'when the new organization does not exist' do
      let(:job_args) { [[user.id], old_organization.id, non_existing_record_id] }

      it_behaves_like 'logs the error and does nothing'
    end
  end

  describe '.sidekiq_retries_exhausted' do
    it 'logs the arguments so the job can be re-run by hand' do
      cursor = { 'state' => 'done', 'id' => 42 }
      job = { 'args' => [[user.id], old_organization.id, new_organization.id, cursor] }

      expect(Gitlab::AppJsonLogger).to receive(:error).with(
        hash_including(
          Labkit::Fields::LOG_MESSAGE => 'User todo transfer failed: retries exhausted',
          Labkit::Fields::ERROR_MESSAGE => 'boom',
          user_ids: [user.id],
          old_organization_id: old_organization.id,
          new_organization_id: new_organization.id,
          cursor: cursor
        )
      )

      described_class.sidekiq_retries_exhausted_block.call(job, StandardError.new('boom'))
    end
  end

  describe '.sidekiq_interruptions_exhausted' do
    it 'logs the arguments of the interrupted job so it can be re-run by hand' do
      cursor = { 'state' => 'done', 'id' => 42 }
      job = { 'args' => [[user.id], old_organization.id, new_organization.id, cursor] }

      expect(Gitlab::AppJsonLogger).to receive(:error).with(
        hash_including(
          Labkit::Fields::LOG_MESSAGE => 'User todo transfer failed: interruptions exhausted',
          user_ids: [user.id],
          old_organization_id: old_organization.id,
          new_organization_id: new_organization.id,
          cursor: cursor
        )
      )

      described_class.interruptions_exhausted_block.call(job)
    end
  end

  it 'limits how many jobs run at once' do
    expect(described_class.get_concurrency_limit).to eq(10)
  end

  it_behaves_like 'an idempotent worker' do
    it 're-points todos authored by the old organization bots' do
      perform_idempotent_work

      expect(todo.reload.author_id).to eq(new_bot.id)
    end
  end
end
