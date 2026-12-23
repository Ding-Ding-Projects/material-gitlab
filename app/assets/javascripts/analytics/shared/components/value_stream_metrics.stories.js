import createMockApollo from 'helpers/mock_apollo_helper';
import { VSA_METRICS_GROUPS } from '../constants';
import FlowMetricsQuery from '../graphql/flow_metrics.query.graphql';
import FOSSFlowMetricsQuery from '../graphql/foss.flow_metrics.query.graphql';
import DoraMetricsQuery from '../graphql/dora_metrics.query.graphql';
import ValueStreamMetrics from './value_stream_metrics.vue';

export default {
  component: ValueStreamMetrics,
  title: 'analytics/shared/components/value_stream_metrics',
  parameters: {
    docs: {
      description: {
        component: 'A metric popover opens when a tile is hovered or focused.',
      },
    },
  },
};

const createMetric = ({ identifier, title, value, unit = null }) => ({
  unit,
  value,
  identifier,
  links: [],
  title,
  __typename: 'ValueStreamAnalyticsMetric',
});

const issues = createMetric({ identifier: 'issues', title: 'New issues', value: 10 });
const deploys = createMetric({ identifier: 'deploys', title: 'Deploys', value: 751 });

const flowMetricsResponse = {
  data: {
    project: null,
    group: {
      id: 'fake-flow-metrics-request',
      flowMetrics: {
        issues,
        cycle_time: createMetric({
          identifier: 'cycle_time',
          title: 'Cycle time',
          value: 4,
          unit: 'days',
        }),
        lead_time: createMetric({
          identifier: 'lead_time',
          title: 'Lead time',
          value: 10,
          unit: 'days',
        }),
        deploys,
        issues_completed: createMetric({
          identifier: 'issues_completed',
          title: 'Issues Completed',
          value: 109,
          unit: 'issues',
        }),
        median_time_to_merge: createMetric({
          identifier: 'median_time_to_merge',
          title: 'Time to Merge',
          value: '0.3',
          unit: 'days',
        }),
        __typename: 'GroupValueStreamAnalyticsFlowMetrics',
      },
    },
  },
};

const fossFlowMetricsResponse = {
  data: {
    project: {
      id: 'fake-flow-metrics-request',
      flowMetrics: { issues, deploys, __typename: 'ProjectValueStreamAnalyticsFlowMetrics' },
    },
  },
};

const doraMetricsResponse = {
  data: {
    project: null,
    group: {
      id: 'fake-dora-metrics-request',
      dora: {
        metrics: [
          {
            date: null,
            deployment_frequency: 23.75,
            change_failure_rate: 0.0566,
            lead_time_for_changes: 23508,
            time_to_restore_service: 72080,
            __typename: 'DoraMetric',
          },
        ],
        __typename: 'Dora',
      },
    },
  },
};

const partialFlowMetricsResponse = {
  data: {
    project: null,
    group: {
      ...flowMetricsResponse.data.group,
      flowMetrics: {
        ...flowMetricsResponse.data.group.flowMetrics,
        cycle_time: { ...flowMetricsResponse.data.group.flowMetrics.cycle_time, value: null },
        deploys: { ...deploys, value: null },
      },
    },
  },
};

const partialDoraMetricsResponse = {
  data: {
    project: null,
    group: {
      ...doraMetricsResponse.data.group,
      dora: {
        ...doraMetricsResponse.data.group.dora,
        metrics: [
          {
            ...doraMetricsResponse.data.group.dora.metrics[0],
            change_failure_rate: null,
            time_to_restore_service: null,
          },
        ],
      },
    },
  },
};

const resolved = (response) => () => Promise.resolve(response);
const pending = () => new Promise(() => {});

const createApolloProvider = ({ flow, foss, dora }) =>
  createMockApollo(
    [
      [FlowMetricsQuery, flow],
      [FOSSFlowMetricsQuery, foss],
      [DoraMetricsQuery, dora],
    ],
    {},
    { typePolicies: { Query: { fields: { project: { merge: false }, group: { merge: false } } } } },
  );

// A provider is created per render so that story state doesn't leak.
const createTemplate =
  (handlers) =>
  (args, { argTypes }) => ({
    components: { ValueStreamMetrics },
    apolloProvider: createApolloProvider(handlers),
    props: Object.keys(argTypes),
    template: `<value-stream-metrics v-bind="$props" />`,
  });

const defaultArgs = {
  requestPath: 'gitlab-org',
  requestParams: { startDate: new Date('2025-01-01'), endDate: new Date('2025-01-31') },
  isLicensed: true,
};

const fullDataHandlers = {
  flow: resolved(flowMetricsResponse),
  foss: resolved(fossFlowMetricsResponse),
  dora: resolved(doraMetricsResponse),
};

export const FullData = createTemplate(fullDataHandlers).bind({});
FullData.args = defaultArgs;

export const GroupedWithDashboardLink = createTemplate(fullDataHandlers).bind({});
GroupedWithDashboardLink.args = {
  ...defaultArgs,
  groupBy: VSA_METRICS_GROUPS,
  dashboardsPath: '/groups/gitlab-org/-/analytics/dashboards/value_streams_dashboard',
};

export const PartialData = createTemplate({
  ...fullDataHandlers,
  flow: resolved(partialFlowMetricsResponse),
  dora: resolved(partialDoraMetricsResponse),
}).bind({});
PartialData.args = defaultArgs;

export const Unlicensed = createTemplate(fullDataHandlers).bind({});
Unlicensed.args = { ...defaultArgs, isLicensed: false };

export const Loading = createTemplate({ flow: pending, foss: pending, dora: pending }).bind({});
Loading.args = defaultArgs;
