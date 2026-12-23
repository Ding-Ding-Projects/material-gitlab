# frozen_string_literal: true

module Security
  module SecurityOrchestrationPolicies
    module CadenceChecker
      VALID_CADENCE = /^((\*|\d{1,2})\s){2}(.+\s?){3}$/

      def valid_cadence?(cadence)
        return false if cadence == '* * * * *'

        cadence.match?(VALID_CADENCE)
      end

      # @note With a fixed minute and hour, the other fields can only pick days, so it fires at most once a day.
      #   A sixth field would make the first one seconds, so only five-field cadences qualify.
      def at_most_daily_cadence?(cadence)
        fields = cadence.split

        valid_cadence?(cadence) && fields.size == 5 && fields.first(2).all? { |field| field.match?(/\A\d{1,2}\z/) }
      end

      def log_invalid_cadence_error(project_id, cadence)
        Gitlab::AppJsonLogger.info(event: 'scheduled_scan_execution_policy_validation',
          message: 'Invalid cadence',
          project_id: project_id,
          cadence: cadence)
      end
    end
  end
end
