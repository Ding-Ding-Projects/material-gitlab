# frozen_string_literal: true

module SecretsManagement
  module ProjectSecrets
    # Stores the replacement for a remediated leaked credential as a project secret.
    # Used by Security::SecretDetection::Remediation::LeakedTokenService.
    class RemediationStorageService < ProjectBaseService
      include Secrets::ReadMetadataServiceHelpers

      def with_lease(&)
        with_exclusive_lease_for(project, &)
      end

      def preflight(name:, description:, environment:, branch:)
        # Rotation revokes the leaked credential and can't be undone, so reject anything cheap
        # that would make the store fail before we ever touch it.
        unless project.secrets_manager&.usable?
          return error(secrets_manager_inactive_response.message, :secrets_manager_inactive)
        end

        unless project.self_and_ancestors_active?
          return error(
            _('You cannot perform write operations on an archived project or a project pending deletion.'),
            :namespace_inactive
          )
        end

        entitlement_error = validate_entitlement(action: 'written')
        return entitlement_error if entitlement_error

        secret = ProjectSecret.new(
          name: name,
          description: description,
          project: project,
          branch: branch,
          environment: environment
        )
        return validation_error(secret) unless secret.valid?

        unless user_capable?(name, BaseSecretsPermission::CAPABILITIES[:create])
          return error(_('You are not allowed to create secrets in this project'), :create_forbidden)
        end

        if secret_exists?(name)
          return error(format(_("A secret named '%{name}' already exists"), name: name), :secret_exists)
        end

        return secrets_limit_exceeded_error if secrets_limit_exceeded?

        nil
      end

      def store(name:, value:, environment:, branch:, description:)
        CreateService.new(project, current_user).execute_without_lease(
          name: name,
          value: value,
          environment: environment,
          branch: branch,
          description: description
        )
      end

      private

      delegate :secrets_manager, to: :project

      def secret_exists?(name)
        ProjectSecrets::ReadMetadataService.new(project, current_user)
          .execute(name, include_rotation_info: false, write_capability: BaseSecretsPermission::CAPABILITIES[:create])
          .success?
      end

      def secrets_limit_exceeded?
        SecretsManagement::ProjectSecretsCountService.new(project, current_user).secrets_limit_exceeded?
      end

      def validation_error(secret)
        ServiceResponse.error(message: secret.errors.full_messages.to_sentence, payload: { secret: secret },
          reason: :invalid_secret)
      end

      def secrets_limit_exceeded_error
        error(_('Maximum number of secrets for this project has been reached'), :secrets_limit_exceeded)
      end

      def error(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end
    end
  end
end
