# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::Trials::ApplyTrialService, :saas, :use_clean_rails_memory_store_caching, feature_category: :acquisition do
  let_it_be(:namespace) { create(:group_with_plan) }
  let_it_be(:user) { create(:user, owner_of: namespace) }

  let(:trial_user_information) { { namespace_id: namespace.id, sync_to_gl: true } }
  let(:apply_trial_params) do
    {
      uid: user.id,
      trial_user_information: trial_user_information
    }
  end

  before do
    Rails.cache.write("namespaces:eligible_trials:#{namespace.id}", GitlabSubscriptions::Trials::TRIAL_TYPES)
  end

  describe '.execute' do
    before do
      allow_trial_creation(namespace, trial_user_information)
    end

    subject(:execute) { described_class.execute(**apply_trial_params) }

    context 'when trial is applied successfully' do
      it 'returns success: true' do
        expect(execute).to be_success
      end
    end
  end

  describe '#execute' do
    subject(:execute) { described_class.new(**apply_trial_params).execute }

    context 'when trial is applied successfully' do
      let(:trial_user_information) do
        {
          namespace_id: namespace.id,
          sync_to_gl: true,
          add_on_name: 'duo_enterprise'
        }
      end

      context 'when namespace has a free plan' do
        it 'uses FREE_TRIAL_TYPE_V2 for free plan namespaces' do
          allow_trial_creation(
            namespace,
            trial_user_information.merge(trial_type: GitlabSubscriptions::Trials::FREE_TRIAL_TYPE_V2)
          )

          expect(execute).to be_success
        end

        it 'clears the dap access cache for the user' do
          allow_trial_creation(
            namespace,
            trial_user_information.merge(trial_type: GitlabSubscriptions::Trials::FREE_TRIAL_TYPE_V2)
          )

          expect(::Ai::UserAuthorizer).to receive(:clear_group_with_ai_available_cache).with(user.id)

          expect(execute).to be_success
        end
      end

      context 'when namespace has a premium plan' do
        let_it_be(:namespace) { create(:group_with_plan, plan: :premium_plan) }

        it 'uses PREMIUM_TRIAL_TYPE_V2 for premium plan namespaces' do
          allow_trial_creation(
            namespace,
            trial_user_information.merge(trial_type: GitlabSubscriptions::Trials::PREMIUM_TRIAL_TYPE_V2)
          )

          expect(execute).to be_success
        end
      end
    end

    context 'when valid to generate a trial' do
      context 'when trial is applied successfully' do
        before do
          allow_trial_creation(namespace, trial_user_information)
        end

        it 'returns success: true' do
          allow(Namespace.sticking).to receive(:find_caught_up_replica).and_call_original
          expect(Namespace.sticking).to receive(:find_caught_up_replica).with(:namespace, namespace.id)

          expect(execute).to be_success
        end

        it 'does not auto-assign a duo seat' do
          expect { execute }.not_to change { user.assigned_add_ons.count }
        end

        context 'when namespace has already had a trial' do
          let_it_be(:namespace) do
            create(
              :group_with_plan,
              plan: :free_plan,
              trial: true,
              trial_starts_on: 2.years.ago,
              trial_ends_on: 1.year.ago
            )
          end

          it { is_expected.to be_success }
        end
      end

      context 'with error while applying the trial' do
        before do
          allow(Gitlab::SubscriptionPortal::Client)
            .to receive(:generate_trial)
            .and_return(success: false, data: { errors: ['some error'] })
        end

        it 'returns success: false with errors and reason' do
          expect(execute).to be_error.and have_attributes(
            message: ['some error'], reason: described_class::GENERIC_TRIAL_ERROR,
            payload: { cdot_status: nil, cdot_unavailable: false }
          )
        end

        context 'when CustomersDot is unavailable' do
          before do
            allow(Gitlab::SubscriptionPortal::Client)
              .to receive(:generate_trial)
              .and_return(success: false, data: { errors: ['some error'] }, status: 503, unavailable: true)
          end

          it 'passes the status and outage marker on' do
            expect(execute.payload).to eq(cdot_status: 503, cdot_unavailable: true)
          end
        end
      end
    end

    context 'when the params break the trial request contract' do
      let(:trial_user_information) { super().except(:sync_to_gl).merge(unknown_param: true) }
      let(:message) do
        'Params do not match the CustomersDot trial request contract: ' \
          'object at `/trial_user` is missing required properties: sync_to_gl; ' \
          'object property at `/trial_user/unknown_param` is a disallowed additional property'
      end

      it 'raises in development and test without calling CustomersDot' do
        expect(Gitlab::SubscriptionPortal::Client).not_to receive(:generate_trial)

        expect { execute }.to raise_error(GitlabSubscriptions::PortalRequestParams::ViolationError, message)
      end

      it 'reports the violations and still applies the trial in production' do
        allow(Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)
        expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).with(
          an_instance_of(GitlabSubscriptions::PortalRequestParams::ViolationError)
            .and(having_attributes(message: message)),
          contract: :trial
        ).and_call_original
        allow_trial_creation(namespace, trial_user_information)

        expect(execute).to be_success
      end
    end

    context 'when not valid to generate a trial' do
      context 'when namespace_id is not in the trial_user_information' do
        let(:trial_user_information) { {} }

        it 'returns success: false with errors' do
          expect(execute).to be_error.and have_attributes(message: /Not valid to generate a trial/)
        end
      end

      context 'when namespace does not exist' do
        let(:trial_user_information) { { namespace_id: non_existing_record_id } }

        it 'returns success: false with errors' do
          expect(execute).to be_error.and have_attributes(message: /Not valid to generate a trial/)
        end
      end

      context 'when namespace is already on a trial' do
        let_it_be(:namespace) do
          create(
            :group_with_plan,
            plan: :ultimate_trial_plan,
            trial: true,
            trial_starts_on: 2.years.ago,
            trial_ends_on: 1.year.ago
          )
        end

        it 'returns success: false with errors' do
          expect(execute).to be_error.and have_attributes(message: /Not valid to generate a trial/)
        end
      end
    end
  end

  describe 'group_page_retrial_card retrial_started tracking', :experiment do
    subject(:execute) { described_class.new(**apply_trial_params).execute }

    let(:trial_success) { true }

    before do
      allow(Gitlab::SubscriptionPortal::Client).to receive(:generate_trial).and_return(success: trial_success)
    end

    shared_examples 'does not track retrial_started' do
      it 'does not track retrial_started' do
        execute

        expect_no_snowplow_event(
          category: 'group_page_retrial_card', action: :retrial_started, namespace: anything, context: anything
        )
      end
    end

    def expect_retrial_started(variant)
      expect_snowplow_event(
        category: 'group_page_retrial_card',
        action: :retrial_started,
        namespace: namespace,
        context: [{
          schema: 'iglu:com.gitlab/gitlab_experiment/jsonschema/1-0-3',
          data: a_hash_including(experiment: 'group_page_retrial_card', variant: variant.to_s)
        }]
      )
    end

    context 'when the trial is applied to an assigned group' do
      where(:variant) { %i[candidate control] }

      with_them do
        before do
          stub_experiments(group_page_retrial_card: { variant: variant, assigned: true })
        end

        it 'tracks retrial_started for the assigned variant' do
          expect(execute).to be_success

          expect_retrial_started(variant)
        end
      end
    end

    context 'with a real cached assignment', :clean_gitlab_redis_shared_state do
      before do
        stub_feature_flags(group_page_retrial_card: true)
        allow(Gitlab::Experiment::Configuration).to receive(:cache).and_call_original
        experiment(:group_page_retrial_card, namespace: namespace).cache.delete
      end

      context 'when the group page assigned the group' do
        before do
          experiment(:group_page_retrial_card, namespace: Group.find(namespace.id)).run(:candidate)
        end

        it 'tracks retrial_started with the cached variant' do
          expect(execute).to be_success

          expect_retrial_started(:candidate)
        end
      end

      context 'when the group was never assigned' do
        it_behaves_like 'does not track retrial_started'
      end
    end

    context 'when the trial is not applied' do
      let(:trial_success) { false }

      before do
        stub_experiments(group_page_retrial_card: { variant: :candidate, assigned: true })
      end

      it_behaves_like 'does not track retrial_started'
    end
  end

  describe '#valid_to_generate_trial?' do
    subject(:valid_to_generate_trial) { described_class.new(**apply_trial_params).valid_to_generate_trial? }

    context 'when it is valid to generate a trial' do
      it { is_expected.to be true }
    end

    context 'when namespace_id is not in the trial_user_information' do
      let(:trial_user_information) { {} }

      it { is_expected.to be false }
    end

    context 'when namespace does not exist' do
      let(:trial_user_information) { { namespace_id: non_existing_record_id } }

      it { is_expected.to be false }
    end

    context 'when ineligible' do
      before do
        Rails.cache.write("namespaces:eligible_trials:#{namespace.id}", ['gitlab_duo_pro'])
      end

      it { is_expected.to be false }
    end

    context 'with valid plans' do
      where(plan: ::Plan::PLANS_ELIGIBLE_FOR_TRIAL)

      with_them do
        let(:namespace) { create(:group_with_plan, plan: "#{plan}_plan") }

        it { is_expected.to be true }
      end
    end

    context 'with an invalid plan' do
      let_it_be(:namespace) { create(:group_with_plan, plan: :ultimate_plan) }

      it { is_expected.to be false }
    end
  end

  def allow_trial_creation(_namespace, trial_user)
    allow(Gitlab::SubscriptionPortal::Client)
      .to receive(:generate_trial).with({ uid: user.id, trial_user: trial_user }).and_return(success: true)
  end
end
