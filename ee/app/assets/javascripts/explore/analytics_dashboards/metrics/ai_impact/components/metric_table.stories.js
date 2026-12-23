import { GlAlert } from '@gitlab/ui';
import { AI_METRICS, DORA_METRICS, FLOW_METRICS } from '~/analytics/shared/constants';
import MetricTable from './metric_table.vue';
import { createMetricTableApolloProvider } from './stories_helpers';

export default {
  component: MetricTable,
  title: 'ee/explore/analytics_dashboards/metrics/ai_impact/components/metric_table',
  argTypes: {
    // These are provided, or used to build the Apollo client, once when the story mounts,
    // so changing them live has no effect.
    requestHandler: { control: false },
    glAbilities: { control: false },
    dataSourceClickhouse: { control: false },
    mergeRequestThroughputDataSourceClickhouse: { control: false },
  },
};

const loadingHandler = () => new Promise(() => {});
const errorHandler = () => Promise.reject(new Error('error'));

// The table only renders the rows. In the dashboard, its parent panel renders the alerts.
const Template = (args, { argTypes }) => ({
  apolloProvider: createMetricTableApolloProvider(args.requestHandler),
  components: { MetricTable, GlAlert },
  props: Object.keys(argTypes),
  provide() {
    return {
      glAbilities: this.glAbilities,
      dataSourceClickhouse: this.dataSourceClickhouse,
      mergeRequestThroughputDataSourceClickhouse: this.mergeRequestThroughputDataSourceClickhouse,
    };
  },
  data() {
    return { alerts: [], warnings: [] };
  },
  methods: {
    setAlerts({ alerts, warnings }) {
      this.alerts = alerts;
      this.warnings = warnings;
    },
  },
  template: `
    <div>
      <gl-alert v-for="alert in alerts" :key="alert" variant="danger" :dismissible="false" class="gl-mb-3">
        {{ alert }}
      </gl-alert>
      <gl-alert v-for="warning in warnings" :key="warning" variant="warning" :dismissible="false" class="gl-mb-3">
        {{ warning }}
      </gl-alert>
      <metric-table
        :namespace="namespace"
        :metric-links="metricLinks"
        :include-metrics="includeMetrics"
        :exclude-metrics="excludeMetrics"
        :abilities="abilities"
        @set-alerts="setAlerts"
      />
    </div>`,
});

const defaultArgs = {
  namespace: 'gitlab-org/gitlab',
  metricLinks: {},
  includeMetrics: [],
  excludeMetrics: [],
  abilities: null,
  requestHandler: null,
  glAbilities: {
    readDora4Analytics: true,
    readCycleAnalytics: true,
    readSecurityResource: true,
  },
  dataSourceClickhouse: true,
  mergeRequestThroughputDataSourceClickhouse: false,
};

export const FullTableWithTrends = Template.bind({});
FullTableWithTrends.args = defaultArgs;

export const Loading = Template.bind({});
Loading.args = { ...defaultArgs, requestHandler: loadingHandler };

export const SubsetOfMetrics = Template.bind({});
SubsetOfMetrics.args = {
  ...defaultArgs,
  includeMetrics: [
    DORA_METRICS.DEPLOYMENT_FREQUENCY,
    FLOW_METRICS.CYCLE_TIME,
    AI_METRICS.DUO_USED_COUNT,
    AI_METRICS.DUO_AGENT_PLATFORM_CHATS,
  ],
};

export const RestrictedRows = Template.bind({});
RestrictedRows.args = {
  ...defaultArgs,
  glAbilities: {
    readDora4Analytics: false,
    readCycleAnalytics: true,
    readSecurityResource: false,
  },
};

export const QueryError = Template.bind({});
QueryError.args = { ...defaultArgs, requestHandler: errorHandler };
