import createMockApollo from 'helpers/mock_apollo_helper';
import getAgentPlatformCreditsSyncedAtQuery from '../../graphql/get_agent_platform_credits_synced_at.query.graphql';
import DapCreditsTooltip from './dap_credits_tooltip.vue';

export default {
  component: DapCreditsTooltip,
  title: 'ee/explore/analytics_dashboards/components/tooltip_templates/dap_credits_tooltip',
  argTypes: {
    // The Apollo client is created once when the story renders, so changing these live has no effect.
    requestHandler: { control: false },
    syncedMinutesAgo: { control: false },
  },
};

const buildResponse = (syncedAt) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: 'gid://gitlab/Organizations::Organization/1',
      analytics: { __typename: 'Analytics', agentPlatformCreditsSyncedAt: syncedAt },
    },
  },
});

const loadingHandler = () => new Promise(() => {});
const errorHandler = () => Promise.reject(new Error('error'));

const Template = (args, { argTypes }) => {
  const { requestHandler, syncedMinutesAgo } = args;
  const syncedAt =
    syncedMinutesAgo === null
      ? null
      : new Date(Date.now() - syncedMinutesAgo * 60 * 1000).toISOString();

  return {
    apolloProvider: createMockApollo([
      [
        getAgentPlatformCreditsSyncedAtQuery,
        requestHandler ?? (() => Promise.resolve(buildResponse(syncedAt))),
      ],
    ]),
    components: { DapCreditsTooltip },
    props: Object.keys(argTypes),
    template: `
      <div class="gl-rounded-base gl-border gl-p-4" style="max-width: 320px">
        <dap-credits-tooltip :description="description" :filters="filters" />
      </div>`,
  };
};

const defaultArgs = {
  description: 'Credits consumed by Duo Agent Platform sessions in the selected period.',
  filters: { groups: ['gitlab-org'], projects: [] },
  requestHandler: null,
  syncedMinutesAgo: 5,
};

export const SyncedMinutesAgo = Template.bind({});
SyncedMinutesAgo.args = defaultArgs;

export const Loading = Template.bind({});
Loading.args = { ...defaultArgs, requestHandler: loadingHandler };

export const QueryFailed = Template.bind({});
QueryFailed.args = { ...defaultArgs, requestHandler: errorHandler };

export const NeverSynced = Template.bind({});
NeverSynced.args = { ...defaultArgs, syncedMinutesAgo: null };

export const NoScope = Template.bind({});
NoScope.args = { ...defaultArgs, filters: { groups: [], projects: [] } };
