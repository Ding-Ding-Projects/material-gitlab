# frozen_string_literal: true

module Ai
  module ModelSelection
    class AllowlistAuditor
      include ::Gitlab::Utils::StrongMemoize

      ENABLED_EVENT = 'model_selection_allowlist_enabled'
      DISABLED_EVENT = 'model_selection_allowlist_disabled'
      UPDATED_EVENT = 'model_selection_allowlist_updated'

      def initialize(
        feature_setting:, scope:, current_user:, model_definition_parser:, previously_enabled:, previous_model_refs:)
        @feature_setting = feature_setting
        @scope = scope
        @current_user = current_user
        @model_definition_parser = model_definition_parser
        @previously_enabled = previously_enabled
        @previous_model_refs = previous_model_refs
      end

      def execute
        return unless event_name

        ::Gitlab::Audit::Auditor.audit(
          name: event_name,
          author: current_user || ::Gitlab::Audit::UnauthenticatedAuthor.new,
          scope: scope,
          target: target,
          target_details: target_details,
          message: message,
          additional_details: additional_details
        )
      end

      private

      attr_reader :feature_setting, :scope, :current_user, :model_definition_parser, :previously_enabled,
        :previous_model_refs

      def event_name
        if !previously_enabled && enabled?
          ENABLED_EVENT
        elsif previously_enabled && !enabled?
          DISABLED_EVENT
        elsif enabled? && (added_refs.any? || removed_refs.any?)
          UPDATED_EVENT
        end
      end
      strong_memoize_attr :event_name

      def enabled?
        feature_setting.model_allowlist_enabled
      end

      # @note Uses the effective set, not the stored refs: the chosen model is allowed implicitly
      #   and never persisted, but the admin selected it and expects to see it listed.
      def current_model_refs
        feature_setting.effective_allowed_model_refs(model_definition_parser)
      end
      strong_memoize_attr :current_model_refs

      def added_refs
        current_model_refs - previous_model_refs
      end

      def removed_refs
        previous_model_refs - current_model_refs
      end

      # @note The instance has no record to target, so the feature setting stands in for it.
      def target
        instance_scope? ? feature_setting : scope
      end

      # @note `Gitlab::Audit::Target#details` falls back to `#name`, which the feature setting lacks.
      def target_details
        instance_scope? ? feature_setting.title : scope.name
      end

      def instance_scope?
        scope.is_a?(::Gitlab::Audit::InstanceScope)
      end

      def additional_details
        details = { feature: feature_setting.feature, enabled: enabled?, models_list: model_labels(current_model_refs) }
        return details unless event_name == UPDATED_EVENT

        details.merge(added_models: model_labels(added_refs), removed_models: model_labels(removed_refs))
      end

      # @note Records the name the admin saw, so the entry stays readable after a model is renamed
      #   or dropped from the catalog.
      def model_labels(model_refs)
        model_refs.map do |model_ref|
          model = model_definition_parser&.model_with_ref(model_ref) || {}

          model[:name].presence || model_ref
        end
      end

      def message
        action = { ENABLED_EVENT => 'enabled', DISABLED_EVENT => 'disabled', UPDATED_EVENT => 'updated' }[event_name]

        parts = ["Model allowlist for feature #{feature_setting.feature} #{action}"]
        parts << "for #{scope.class.name} with ID #{scope.id}" unless instance_scope?
        parts << "with models: #{model_labels(current_model_refs).join(', ')}" if current_model_refs.any?

        parts.join(' ')
      end
    end
  end
end
