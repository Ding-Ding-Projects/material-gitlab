import {
  CONTRIBUTOR_METRICS,
  DORA_METRICS,
  FLOW_METRICS,
  VALUE_STREAM_METRIC_METADATA,
  VALUE_STREAM_METRIC_TILE_METADATA,
} from '../constants';
import MetricTile from './metric_tile.vue';

export default {
  component: MetricTile,
  title: 'analytics/shared/components/metric_tile',
  parameters: {
    docs: {
      description: {
        component: 'The metric popover opens when the tile is hovered or focused.',
      },
    },
  },
};

const Template = (args, { argTypes }) => ({
  components: { MetricTile },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-h-20 gl-p-5">
      <metric-tile v-bind="$props" />
    </div>`,
});

const groupPath = 'gitlab-org';
const projectPath = 'gitlab-org/gitlab';

const tileMetric = ({ identifier, value, unit }) => ({
  ...VALUE_STREAM_METRIC_TILE_METADATA[identifier],
  identifier,
  value,
  unit,
});

export const WithValueAndUnit = Template.bind({});
WithValueAndUnit.args = {
  namespacePath: groupPath,
  metric: tileMetric({
    identifier: DORA_METRICS.DEPLOYMENT_FREQUENCY,
    value: '23.75',
    unit: '/day',
  }),
};

export const WithDaysUnit = Template.bind({});
WithDaysUnit.args = {
  namespacePath: groupPath,
  metric: tileMetric({
    identifier: DORA_METRICS.LEAD_TIME_FOR_CHANGES,
    value: '0.27',
    unit: 'days',
  }),
};

export const NoValue = Template.bind({});
NoValue.args = {
  namespacePath: groupPath,
  metric: tileMetric({
    identifier: DORA_METRICS.TIME_TO_RESTORE_SERVICE,
    value: '-',
    unit: 'days',
  }),
};

export const WithDrillDownLink = Template.bind({});
WithDrillDownLink.args = {
  namespacePath: groupPath,
  metric: {
    ...VALUE_STREAM_METRIC_METADATA[CONTRIBUTOR_METRICS.COUNT],
    identifier: CONTRIBUTOR_METRICS.COUNT,
    label: 'Contributor count',
    value: '42',
    unit: '',
  },
};

export const WithDrillDownLinkForProject = Template.bind({});
WithDrillDownLinkForProject.args = {
  namespacePath: projectPath,
  isProjectNamespace: true,
  metric: tileMetric({ identifier: FLOW_METRICS.ISSUES, value: '1250', unit: '' }),
};

export const WithoutDrillDownLink = Template.bind({});
WithoutDrillDownLink.args = {
  namespacePath: groupPath,
  metric: tileMetric({ identifier: FLOW_METRICS.LEAD_TIME, value: '10', unit: 'days' }),
};
