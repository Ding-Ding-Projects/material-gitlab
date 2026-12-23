# frozen_string_literal: true

module Ai
  module ModelSelection
    class BaseUpdateAllowlistService
      def initialize(user:, feature:, enabled:, model_refs:)
        @user = user
        @feature = feature
        @enabled = enabled
        @model_refs = model_refs
      end

      def execute
        return feature_not_supported_error(feature_setting) unless feature_setting.model_allowlist_supported?

        catalog = ::Ai::ModelSelection::ModelDefinitions.fetch(user)

        return ServiceResponse.error(message: catalog.error_message) unless catalog.success?

        previously_enabled = feature_setting.model_allowlist_enabled
        previous_model_refs = feature_setting.effective_allowed_model_refs(catalog.parser)

        normalized_refs = feature_setting.normalize_allowlist_model_refs(
          model_refs,
          enabled: enabled,
          model_definition_parser: catalog.parser
        )

        update_params = {
          model_allowlist_enabled: enabled,
          model_allowlist_gitlab_model_refs: normalized_refs,
          model_definitions: catalog.payload
        }

        if feature_setting.update(update_params)
          record_audit_event(catalog.parser, previously_enabled, previous_model_refs)

          ServiceResponse.success(payload: feature_setting)
        else
          ServiceResponse.error(payload: feature_setting, message: feature_setting.errors.full_messages.join(", "))
        end
      end

      private

      attr_reader :user, :feature, :enabled, :model_refs

      def feature_setting
        raise ::Gitlab::AbstractMethodError
      end

      def audit_scope
        raise ::Gitlab::AbstractMethodError
      end

      def feature_not_supported_error(setting)
        ServiceResponse.error(
          payload: setting,
          message: format(
            _("Model allowlists are not supported for the feature '%{feature}'."),
            feature: feature
          )
        )
      end

      def record_audit_event(model_definition_parser, previously_enabled, previous_model_refs)
        ::Ai::ModelSelection::AllowlistAuditor.new(
          feature_setting: feature_setting,
          scope: audit_scope,
          current_user: user,
          model_definition_parser: model_definition_parser,
          previously_enabled: previously_enabled,
          previous_model_refs: previous_model_refs
        ).execute
      end
    end
  end
end
