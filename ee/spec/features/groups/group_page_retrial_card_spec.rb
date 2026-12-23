# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group page re-trial card experiment', :js, :saas, :with_namespace_eligible_trials,
  feature_category: :activation do
  include SubscriptionPortalHelpers

  let_it_be(:user) { create(:user) }
  let!(:group) do
    create(
      :group_with_plan,
      plan: :free_plan,
      trial: true,
      trial_starts_on: 200.days.ago,
      trial_ends_on: 170.days.ago,
      owners: user
    )
  end

  before do
    stub_signing_key
    stub_application_setting(check_namespace_plan: true)
    stub_billing_plans(group.id)
    stub_subscription_monthly_commitment_request
    stub_experiments(group_page_retrial_card: { variant: variant, assigned: true })
    sign_in(user)
  end

  # @note Runs the service both trial entry points share, so only CustomersDot is stubbed.
  def apply_trial
    stub_cdot_trial
    result = GitlabSubscriptions::Trials::ApplyTrialService.new(
      uid: user.id, trial_user_information: { namespace_id: group.id, sync_to_gl: true }
    ).execute

    expect(result).to be_success
  end

  shared_examples 'group_page_retrial_card journey' do
    it 'emits every event the journey declares for its variant', :capture_snowplow_events do
      visit group_path(group)

      walk_journey

      expect_snowplow_tracking_journey('group_page_retrial_card', variant: variant)
    end
  end

  context 'when the group is assigned to candidate' do
    let(:variant) { :candidate }

    it_behaves_like 'group_page_retrial_card journey' do
      def walk_journey
        expect(page).to have_testid('re-trial-card')

        find_by_testid('re-trial-card-cta').click

        wait_for_snowplow_event(action: 'click_retrial_card')

        visit group_billings_path(group)

        expect(page).to have_testid('re-trial-card')

        visit group_path(group)

        find_by_testid('re-trial-card-dismiss').click

        expect(page).to have_no_testid('re-trial-card')

        wait_for('dismissal callout saved', polling_interval: 0.5) do
          Users::GroupCallout.exists?(user: user, group: group, feature_name: BillingPlansHelper::RETRIAL_CARD_CALLOUT)
        end

        apply_trial
      end
    end
  end

  context 'when the group is assigned to control' do
    let(:variant) { :control }

    it_behaves_like 'group_page_retrial_card journey' do
      def walk_journey
        expect(page).to have_no_testid('re-trial-card')

        visit group_billings_path(group)

        expect(page).to have_testid('re-trial-card')

        find_by_testid('re-trial-card-cta').click

        wait_for_snowplow_event(action: 'click_retrial_card')

        visit group_billings_path(group)

        find_by_testid('re-trial-card-dismiss').click

        expect(page).to have_no_testid('re-trial-card')

        apply_trial
      end
    end
  end
end
