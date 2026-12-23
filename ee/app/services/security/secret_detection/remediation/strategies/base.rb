# frozen_string_literal: true

module Security
  module SecretDetection
    module Remediation
      module Strategies
        # Contract for the steps of leaked token remediation that depend on the kind of token.
        # `LeakedTokenService` owns the orchestration; a strategy owns everything about one kind.
        #
        # - `resolve` returns the leaked credential, or nil when the strategy does not handle the finding.
        # - `precheck` returns nil, or an error ServiceResponse when the credential must not be rotated.
        # - `rotate` revokes the credential and returns a ServiceResponse with `payload[:replacement]`.
        # - `replacement_value` and `replacement_name` describe the replacement to store and to revoke manually.
        # - `revoke` revokes the replacement and returns a ServiceResponse.
        # - `telemetry_property` is the `property` label of the outcome event.
        # - `replacement_log_fields` identify the replacement in logs and error tracking.
        class Base
          def initialize(project, current_user)
            @project = project
            @current_user = current_user
          end

          def resolve(_finding)
            raise Gitlab::AbstractMethodError
          end

          def precheck(_credential)
            raise Gitlab::AbstractMethodError
          end

          def rotate(_credential)
            raise Gitlab::AbstractMethodError
          end

          def replacement_value(_replacement)
            raise Gitlab::AbstractMethodError
          end

          def replacement_name(_replacement)
            raise Gitlab::AbstractMethodError
          end

          def revoke(_replacement)
            raise Gitlab::AbstractMethodError
          end

          def telemetry_property(_credential)
            nil
          end

          def replacement_log_fields(_replacement)
            raise Gitlab::AbstractMethodError
          end

          private

          attr_reader :project, :current_user

          def error(message, reason)
            ServiceResponse.error(message: message, reason: reason)
          end
        end
      end
    end
  end
end
