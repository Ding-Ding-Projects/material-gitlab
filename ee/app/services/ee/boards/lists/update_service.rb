# frozen_string_literal: true

module EE
  module Boards
    module Lists
      module UpdateService
        extend ::Gitlab::Utils::Override

        private

        override :execute_by_params
        def execute_by_params(list)
          updated_max_limits = update_max_limits(list)

          super || updated_max_limits
        end

        def update_max_limits(list)
          return unless list.wip_limits_available? && can_admin?(list)

          attrs = max_limit_settings_by_params
          list.update(attrs) unless attrs.empty?
        end

        def max_limit_settings_by_params
          {}.tap do |attrs|
            attrs[:max_issue_count] = params[:max_issue_count].to_i if params[:max_issue_count].present?
            attrs[:max_issue_weight] = params[:max_issue_weight].to_i if params[:max_issue_weight].present?
            attrs[:limit_metric] = params[:limit_metric] if params.key?(:limit_metric)
          end
        end
      end
    end
  end
end
