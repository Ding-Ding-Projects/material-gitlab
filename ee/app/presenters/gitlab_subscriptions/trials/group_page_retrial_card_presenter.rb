# frozen_string_literal: true

module GitlabSubscriptions
  module Trials
    class GroupPageRetrialCardPresenter
      include Gitlab::Experiment::Dsl
      include Gitlab::Utils::StrongMemoize

      def initialize(group, user:)
        @group = group
        @user = user
      end

      def show_card?
        return false unless card_applicable?

        retrial_experiment = experiment(:group_page_retrial_card, namespace: group)
        return false unless retrial_experiment.enabled?
        # Billing also hides the card during the 45-day post-trial usage window. CustomersDot's
        # 90-day re-trial wait covers that here, so revisit this if the wait drops below 45 days.
        return false unless group.eligible_for_retrial?

        retrial_experiment.run
        retrial_experiment.assigned.name == :candidate
      end
      strong_memoize_attr :show_card?

      def card_data
        {
          eligibleForRetrial: true,
          canStartTrial: can_edit_billing?,
          retrialCardFeatureName: BillingPlansHelper::RETRIAL_CARD_CALLOUT,
          groupId: group.id,
          startTrialPath: ::Gitlab::Routing.url_helpers.new_trial_path(namespace_id: group.id),
          source: 'group_page'
        }
      end

      private

      attr_reader :group, :user

      def card_applicable?
        ::Gitlab::Saas.feature_available?(:subscriptions_trials) &&
          user.present? &&
          group.root? &&
          ::GitlabSubscriptions::Trials.free_plan_expired?(group) &&
          can_edit_billing? &&
          !dismissed?
      end

      def can_edit_billing?
        Ability.allowed?(user, :edit_billing, group)
      end
      strong_memoize_attr :can_edit_billing?

      def dismissed?
        user.dismissed_callout_for_group?(feature_name: BillingPlansHelper::RETRIAL_CARD_CALLOUT, group: group)
      end
    end
  end
end
