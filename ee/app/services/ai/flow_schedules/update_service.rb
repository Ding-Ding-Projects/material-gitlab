# frozen_string_literal: true

module Ai
  module FlowSchedules
    class UpdateService
      include ::Services::ReturnServiceResponses

      def initialize(flow_schedule:, current_user:)
        @flow_schedule = flow_schedule
        @current_user = current_user
      end

      def execute(params)
        unless Ability.allowed?(@current_user, :update_ai_flow_schedule, @flow_schedule.project)
          return error('You are not authorized to manage flow schedules', :forbidden)
        end

        if params[:active] && !@flow_schedule.flow_trigger.active?
          return error('Turn on the flow trigger to activate its schedule', :bad_request)
        end

        @flow_schedule.assign_attributes(params)
        # A person turning the schedule off must not look automatically deactivated to SyncFromTriggerService.
        reset_transient_failure_state if @flow_schedule.active_changed?(from: true, to: false)

        if @flow_schedule.save
          success(flow_schedule: @flow_schedule)
        else
          error(@flow_schedule.errors.full_messages.to_sentence, :bad_request)
        end
      end

      private

      def reset_transient_failure_state
        @flow_schedule.consecutive_transient_failure_count = 0
        @flow_schedule.failing_since = nil
      end
    end
  end
end
