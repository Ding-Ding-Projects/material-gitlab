# frozen_string_literal: true

module Security
  module SecretDetection
    module Remediation
      # Given a secret_detection vulnerability, resolves the leaked credential server-side, rotates it and
      # stores the replacement as a project secret. The caller never sends the credential or its value.
      # Token-kind-specific steps live in Strategies; storing lives in the Secrets Manager.
      class LeakedTokenService < ::BaseService
        include Gitlab::InternalEventsTracking

        def execute(vulnerability_id:, name:, environment: '*', branch: '*', description: nil)
          vulnerability = project.vulnerabilities.find_by_id(vulnerability_id)
          result = validate_vulnerability(vulnerability)

          unless result
            finding = vulnerability.finding
            strategy, credential = resolve_credential(finding)
            result = remediate(finding, strategy, credential, name: name, environment: environment, branch: branch,
              description: description)
          end

          track_outcome(outcome_label(result), strategy, credential)
          result
        rescue StandardError
          # The leaked token may already be revoked when the store raises, so record it before re-raising.
          track_outcome('exception', strategy, credential)
          raise
        end

        private

        def validate_vulnerability(vulnerability)
          unless vulnerability && Ability.allowed?(current_user, :read_vulnerability, vulnerability)
            return error(_('Vulnerability not found'), :vulnerability_not_found)
          end

          unless vulnerability.secret_detection?
            return error(_('Not a secret detection vulnerability'), :not_secret_detection)
          end

          nil
        end

        def remediate(finding, strategy, credential, **attributes)
          unless strategy
            return error(
              _('Could not resolve a GitLab personal access token from this vulnerability'),
              :token_not_resolved
            )
          end

          invalid = strategy.precheck(credential)
          return invalid if invalid

          result = rotate_and_store(strategy, credential, **attributes)

          refresh_token_status(finding) if result.success?

          result
        end

        def resolve_credential(finding)
          strategy_classes = Strategies.all

          strategy_classes.each do |klass|
            strategy = klass.new(project, current_user)
            credential = strategy.resolve(finding)
            return [strategy, credential] if credential
          end

          nil
        end

        def rotate_and_store(strategy, credential, **attributes)
          # Hold the lease from preflight through the store, so a concurrent secret operation
          # can't make the store fail after the leaked credential is revoked.
          storage.with_lease do
            invalid = storage.preflight(**attributes)
            next invalid if invalid

            rotation = strategy.rotate(credential)
            next rotation unless rotation.success?

            store_or_revoke(strategy, rotation.payload[:replacement], **attributes)
          end
        end

        def storage
          @storage ||= SecretsManagement::ProjectSecrets::RemediationStorageService.new(project, current_user)
        end

        def store_or_revoke(strategy, replacement, **attributes)
          # The new value exists only in memory. If it can't be stored, revoke it
          # rather than leave an active credential that nobody can retrieve.
          result = storage.store(value: strategy.replacement_value(replacement), **attributes)
          return result if result.success?

          revoked = revoke(strategy, replacement)
          log_store_failure(strategy, replacement, revoked: revoked, reason: result.reason)

          message = if revoked
                      _('The token was rotated, but the new value could not be stored, so it was revoked. ' \
                        'Create a new token manually. %{message}')
                    else
                      _('The token was rotated, but the new value could not be stored or revoked. ' \
                        'Revoke the token named %{token_name} manually. %{message}')
                    end

          error(
            format(message, message: result.message, token_name: strategy.replacement_name(replacement)),
            :store_failed
          )
        rescue StandardError => error
          # The exception message can carry request details, so only its occurrence is logged.
          revoked = revoke_after_exception(strategy, replacement)
          log_store_failure(strategy, replacement, revoked: revoked, reason: :exception)
          raise error
        end

        def revoke_after_exception(strategy, replacement)
          # A failing cleanup must not hide the store error or skip the log line.
          revoke(strategy, replacement)
        rescue StandardError => revoke_error
          Gitlab::ErrorTracking.track_exception(revoke_error, **strategy.replacement_log_fields(replacement),
            project_id: project.id)
          nil
        end

        def revoke(strategy, replacement)
          result = strategy.revoke(replacement)
          return true if result.success?

          Gitlab::ErrorTracking.track_exception(
            StandardError.new(result.message),
            **strategy.replacement_log_fields(replacement),
            project_id: project.id
          )
          false
        end

        def log_store_failure(strategy, replacement, revoked:, reason:)
          # The leaked credential is already revoked here, so the user may be left without a working one.
          Gitlab::AppJsonLogger.warn(
            Labkit::Fields::CLASS_NAME => self.class.name,
            message: 'Rotated personal access token could not be stored as a project secret',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            **strategy.replacement_log_fields(replacement),
            revoked: revoked,
            store_error_reason: reason
          )
        end

        def track_outcome(label, strategy, credential)
          track_internal_event(
            'rotate_leaked_token_from_vulnerability',
            user: current_user,
            project: project,
            namespace: project.namespace,
            additional_properties: {
              label: label,
              property: strategy&.telemetry_property(credential)
            }.compact
          )
        end

        def outcome_label(result)
          result.success? ? 'success' : (result.reason || :error).to_s
        end

        def refresh_token_status(finding)
          # The token is already rotated and stored here, so a failed status refresh must not fail the request.
          # Mirrors UpdateTokenStatusService#can_run?; the service returns early when gated off and reports no reason.
          unless project.security_setting&.validity_checks_enabled
            Gitlab::AppLogger.info(
              Labkit::Fields::CLASS_NAME => self.class.name,
              Labkit::Fields::LOG_MESSAGE =>
                'Skipped token status refresh after rotating a leaked token: validity checks are disabled',
              Labkit::Fields::GL_PROJECT_ID => project.id,
              vulnerability_finding_id: finding.id
            )
            return
          end

          UpdateTokenStatusService.new.execute_for_vulnerability_finding(finding.id)
        rescue StandardError => e
          Gitlab::ErrorTracking.track_exception(e, vulnerability_finding_id: finding.id)
        end

        def error(message, reason)
          ServiceResponse.error(message: message, reason: reason)
        end
      end
    end
  end
end
