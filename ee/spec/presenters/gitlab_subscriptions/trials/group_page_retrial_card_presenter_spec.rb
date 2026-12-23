# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::Trials::GroupPageRetrialCardPresenter, :saas, :experiment,
  :with_namespace_eligible_trials, feature_category: :activation do
  # rubocop:disable RSpec/FactoryBot/AvoidCreate -- reads persisted trial, membership and callout records
  let_it_be_with_refind(:owner) { create(:user) }
  let_it_be(:group) do
    create(
      :group_with_plan,
      plan: :free_plan,
      trial: true,
      trial_starts_on: 200.days.ago,
      trial_ends_on: 170.days.ago,
      owners: owner
    )
  end

  let(:user) { owner }
  let(:namespace) { group }

  subject(:presenter) { described_class.new(namespace, user: user) }

  shared_examples 'no card and no assignment' do
    it 'does not show the card and does not assign the group' do
      expect(presenter.show_card?).to be(false)
      expect(ApplicationExperiment.published_experiments).not_to have_key('group_page_retrial_card')
    end
  end

  context 'when the group is assigned to candidate' do
    before do
      stub_experiments(group_page_retrial_card: { variant: :candidate, assigned: true })
    end

    it 'shows the card' do
      expect(presenter.show_card?).to be(true)
    end

    it 'publishes the assignment for the frontend' do
      presenter.show_card?

      expect(ApplicationExperiment.published_experiments['group_page_retrial_card']).to include(
        experiment: 'group_page_retrial_card', excluded: false, variant: 'candidate'
      )
    end

    describe '#card_data' do
      it 'returns card data with source group_page' do
        expect(presenter.card_data).to include(
          eligibleForRetrial: true,
          retrialCardFeatureName: 'billing_retrial_card',
          groupId: group.id,
          source: 'group_page'
        )
      end
    end

    describe 'negative eligibility cases (table-driven)' do
      using RSpec::Parameterized::TableSyntax

      let_it_be(:non_owner) { create(:user, maintainer_of: group) }
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:paid_group) { create(:group_with_plan, plan: :ultimate_plan, owners: owner) }
      let_it_be(:never_trialed_group) { create(:group_with_plan, plan: :free_plan, owners: owner) }
      let_it_be(:active_trial_group) do
        create(
          :group_with_plan,
          plan: :free_plan,
          trial: true,
          trial_starts_on: 1.day.ago,
          trial_ends_on: 29.days.from_now,
          owners: owner
        )
      end

      where(:description, :target_namespace, :target_user, :setup) do
        'when not on SaaS'                | ref(:group)                | ref(:owner)     | :not_saas
        'when user is nil'                | ref(:group)                | nil             | nil
        'when group is a subgroup'        | ref(:subgroup)             | ref(:owner)     | nil
        'when user cannot edit billing'   | ref(:group)                | ref(:non_owner) | nil
        'when group is on a paid plan'    | ref(:paid_group)           | ref(:owner)     | nil
        'when group never had a trial'    | ref(:never_trialed_group)  | ref(:owner)     | nil
        'when trial is active'            | ref(:active_trial_group)   | ref(:owner)     | nil
        'when the user dismissed it'      | ref(:group)                | ref(:owner)     | :dismissed
      end

      with_them do
        let(:namespace) { target_namespace }
        let(:user) { target_user }

        before do
          case setup
          when :not_saas
            allow(::Gitlab::Saas).to receive(:feature_available?).and_return(false)
          when :dismissed
            create(:group_callout, user: owner, group: group, feature_name: :billing_retrial_card)
          end
        end

        it_behaves_like 'no card and no assignment'

        it 'does not ask CustomersDot' do
          expect(namespace).not_to receive(:eligible_for_retrial?)

          presenter.show_card?
        end
      end

      context 'when an owner is not allowed to edit billing' do
        before do
          stub_ability(owner, group, edit_billing: false)
        end

        it_behaves_like 'no card and no assignment'
      end

      context 'when the trial ended inside the 90-day wait' do
        let_it_be(:recently_expired_group) do
          create(
            :group_with_plan,
            plan: :free_plan,
            trial: true,
            trial_starts_on: 60.days.ago,
            trial_ends_on: 30.days.ago,
            owners: owner
          )
        end

        let(:namespace) { recently_expired_group }

        before do
          # CustomersDot owns the 90-day rule and returns no trial types for the namespace.
          allow(Gitlab::SubscriptionPortal::Client).to receive(:namespace_eligible_trials)
            .and_return({ success: true, data: { namespaces: { namespace.id.to_s => [] } } })
        end

        it_behaves_like 'no card and no assignment'

        it 'runs the real eligibility path and asks CustomersDot' do
          presenter.show_card?

          expect(Gitlab::SubscriptionPortal::Client).to have_received(:namespace_eligible_trials)
            .with(hash_including(namespace_ids: [namespace.id]))
        end
      end
    end
  end

  context 'when the experiment flag is off' do
    before do
      stub_feature_flags(group_page_retrial_card: false)
    end

    it_behaves_like 'no card and no assignment'

    it 'does not ask CustomersDot' do
      expect(namespace).not_to receive(:eligible_for_retrial?)

      presenter.show_card?
    end
  end

  context 'when the group is assigned to control' do
    before do
      stub_experiments(group_page_retrial_card: { variant: :control, assigned: true })
    end

    it 'does not show the card' do
      expect(presenter.show_card?).to be(false)
    end

    it 'publishes the control assignment for the frontend' do
      presenter.show_card?

      expect(ApplicationExperiment.published_experiments['group_page_retrial_card']).to include(
        experiment: 'group_page_retrial_card', excluded: false, variant: 'control'
      )
    end
  end
  # rubocop:enable RSpec/FactoryBot/AvoidCreate
end
