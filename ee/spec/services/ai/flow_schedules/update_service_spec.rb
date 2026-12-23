# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowSchedules::UpdateService, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be(:maintainer) { create(:user) }
  let_it_be(:project) { create(:project, :in_group, maintainers: maintainer) }
  let!(:flow_trigger) { create(:ai_flow_trigger, :autonomous, project: project) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  let!(:flow_schedule) do
    create(:ai_flow_schedule, flow_trigger: flow_trigger, cron: '0 9 * * 1', description: 'Old')
  end

  let(:current_user) { maintainer }
  let(:params) { { description: 'New', cron: '30 21 * * *' } }
  let(:service) { described_class.new(flow_schedule: flow_schedule, current_user: current_user) }

  subject(:execute) { service.execute(params) }

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    stub_ee_application_setting(duo_features_enabled: true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
  end

  describe '#execute' do
    it 'updates the flow schedule' do
      expect(execute).to be_success
      expect(execute.payload[:flow_schedule]).to have_attributes(
        description: 'New',
        cron: '30 21 * * *'
      )
    end

    it 'recalculates next_run_at when the cron changes' do
      expect { execute }.to change { flow_schedule.reload.next_run_at }
    end

    context 'when the update does not touch the cron' do
      let(:params) { { description: 'New' } }

      it 'preserves next_run_at' do
        expect { execute }.not_to change { flow_schedule.reload.next_run_at }
      end
    end

    context 'when turning off a schedule that has transient failures' do
      let(:params) { { active: false } }

      before do
        flow_schedule.update!(consecutive_transient_failure_count: 2, failing_since: 1.hour.ago)
      end

      it 'clears the transient failure state' do
        expect(execute).to be_success

        expect(flow_schedule.reload).to have_attributes(
          active: false, consecutive_transient_failure_count: 0, failing_since: nil)
        expect(flow_schedule).not_to be_deactivated_automatically
      end
    end

    context 'when turning off a schedule the transient failure cap already deactivated' do
      let(:params) { { active: false } }

      before do
        flow_schedule.update!(
          active: false,
          consecutive_transient_failure_count: Ai::FlowSchedule::MAX_CONSECUTIVE_FAILURES,
          failing_since: (Ai::FlowSchedule::MAX_TRANSIENT_FAILURE_DURATION + 1.hour).ago
        )
      end

      it 'keeps the counters' do
        expect { execute }.not_to change { flow_schedule.reload.consecutive_transient_failure_count }

        expect(flow_schedule).to be_deactivated_automatically
      end
    end

    context 'when the active flag does not change from true to false' do
      let(:params) { { description: 'New' } }

      before do
        flow_schedule.update!(consecutive_transient_failure_count: 2, failing_since: 1.hour.ago)
      end

      it 'keeps the transient failure state' do
        expect { execute }.not_to change { flow_schedule.reload.consecutive_transient_failure_count }
      end
    end

    context 'when the user cannot manage flow schedules' do
      let(:current_user) { create(:user, developer_of: project) }

      it 'returns a forbidden error and changes nothing' do
        expect { execute }.not_to change { flow_schedule.reload.attributes }

        expect(execute).to be_error
        expect(execute.http_status).to eq(:forbidden)
        expect(execute.message).to eq('You are not authorized to manage flow schedules')
      end
    end

    context 'when activating a schedule whose flow trigger is inactive' do
      let(:params) { { active: true } }

      before do
        Ai::FlowTrigger.id_in(flow_trigger.id).update_all(active: false)
        flow_schedule.update!(active: false)
        flow_schedule.reload
      end

      it 'returns an error and keeps the schedule inactive' do
        expect(execute).to be_error
        expect(execute.message).to eq('Turn on the flow trigger to activate its schedule')
        expect(flow_schedule.reload.active).to be(false)
      end
    end

    context 'when params are invalid' do
      let(:params) { { cron: 'not a cron' } }

      it 'returns the validation error and changes nothing' do
        expect { execute }.not_to change { flow_schedule.reload.cron }

        expect(execute).to be_error
        expect(execute.message).to include('Cron syntax is invalid')
      end
    end
  end
end
