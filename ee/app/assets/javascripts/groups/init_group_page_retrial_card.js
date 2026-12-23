import { initSimpleApp } from '~/helpers/init_simple_app_helper';
import ReTrialCard from 'ee/groups/billing/components/components_with_dap_monthly_commit/re_trial_card.vue';

export const initGroupPageRetrialCard = () => {
  initSimpleApp('#js-group-page-retrial-card', ReTrialCard, { withApolloProvider: true });
};
