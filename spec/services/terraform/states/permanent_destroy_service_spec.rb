# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Terraform::States::PermanentDestroyService, feature_category: :infrastructure_as_code do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  describe '#execute', :aggregate_failures do
    let(:state) { create(:terraform_state, project: project, deleted_at: Time.current) }

    subject(:execute) { described_class.new(state, current_user: user).execute }

    context 'when the state is marked for deletion' do
      it 'enqueues the destroy worker with permanent and user_id params and returns success' do
        expect(Terraform::States::DestroyWorker).to receive(:perform_async)
          .with(state.id, { 'permanent' => true, 'user_id' => user.id }).once

        expect(execute).to be_success
      end

      it 'ends the grace period before enqueuing the worker', :freeze_time do
        expect(Terraform::States::DestroyWorker).to receive(:perform_async) do
          expect(state.reload).not_to be_within_grace_period
        end

        execute

        expect(state.reload.deleted_at).to be_like_time(Terraform::State::GRACE_PERIOD.ago)
        expect(Terraform::State.ready_for_destruction).to include(state)
      end

      context 'when the state is modified by another request before the update' do
        before do
          state
          Terraform::State.find(state.id).update!(deleted_at: 1.minute.ago)
        end

        it 'returns an error without enqueuing the worker' do
          expect(Terraform::States::DestroyWorker).not_to receive(:perform_async)

          expect(execute).to be_error
          expect(execute.message).to eq('The state was changed by another request. Try again.')
        end
      end

      context 'when the grace period has already ended' do
        let(:state) do
          create(:terraform_state, project: project, deleted_at: Terraform::State::GRACE_PERIOD.ago - 1.day)
        end

        it 'enqueues the destroy worker without changing deleted_at' do
          expect(Terraform::States::DestroyWorker).to receive(:perform_async)
            .with(state.id, { 'permanent' => true, 'user_id' => user.id }).once

          expect { execute }.not_to change { state.reload.deleted_at }
        end
      end
    end

    context 'when a protection rule applies to the state' do
      before do
        create(:terraform_state_protection_rule,
          project: project,
          state_name: state.name,
          minimum_access_level_for_write: :owner)
      end

      it 'returns an error without enqueuing the worker' do
        expect(Terraform::States::DestroyWorker).not_to receive(:perform_async)

        expect(execute).to be_error
        expect(execute.message).to eq('Write access to this Terraform state is restricted by a protection rule')
        expect(state.reload).to be_within_grace_period
      end

      context 'when the protected_terraform_states feature flag is disabled' do
        before do
          stub_feature_flags(protected_terraform_states: false)
        end

        it 'enqueues the destroy worker and returns success' do
          expect(Terraform::States::DestroyWorker).to receive(:perform_async)
            .with(state.id, { 'permanent' => true, 'user_id' => user.id }).once

          expect(execute).to be_success
        end
      end

      context 'when the user meets the minimum access level' do
        let_it_be(:user) { project.owner }

        it 'enqueues the destroy worker and returns success' do
          expect(Terraform::States::DestroyWorker).to receive(:perform_async)
            .with(state.id, { 'permanent' => true, 'user_id' => user.id }).once

          expect(execute).to be_success
        end
      end
    end

    context 'when the state is not marked for deletion' do
      let(:state) { create(:terraform_state, project: project) }

      it 'returns an error without enqueuing the worker' do
        expect(Terraform::States::DestroyWorker).not_to receive(:perform_async)

        expect(execute).to be_error
        expect(execute.message).to eq('State must be marked for deletion before it can be permanently deleted')
      end
    end

    context 'when the user does not have permission' do
      let_it_be(:user) { create(:user, developer_of: project) }

      it 'returns an error without enqueuing the worker' do
        expect(Terraform::States::DestroyWorker).not_to receive(:perform_async)

        expect(execute).to be_error
        expect(execute.message).to eq('You have insufficient permissions to permanently delete this state')
        expect(state.reload).to be_within_grace_period
      end
    end
  end
end
