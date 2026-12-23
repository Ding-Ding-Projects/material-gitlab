import { GlButton } from '@gitlab/ui';
import MetricPopover from './metric_popover.vue';

export default {
  component: MetricPopover,
  title: 'analytics/shared/components/metric_popover',
  parameters: {
    docs: {
      description: {
        component: 'The popover opens when its target is hovered or focused.',
      },
    },
  },
};

const Template = (args, { argTypes }) => ({
  components: { GlButton, MetricPopover },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-flex gl-h-26 gl-items-end gl-justify-center">
      <gl-button :id="target">Hover or focus me</gl-button>
      <metric-popover v-bind="$props" />
    </div>`,
});

const metric = {
  label: 'Deployment frequency',
  description: 'Average number of deployments to production per day.',
};

const metricUrl = '/gitlab-org/gitlab/-/analytics/value_stream_analytics';
const docsLink = '/help/user/analytics/_index';

export const Default = Template.bind({});
Default.args = { metric, target: 'metric-popover-target-default' };

export const WithMetricUrl = Template.bind({});
WithMetricUrl.args = { metric, metricUrl, target: 'metric-popover-target-with-metric-url' };

export const WithDocsLink = Template.bind({});
WithDocsLink.args = {
  metric: { ...metric, docsLink },
  target: 'metric-popover-target-with-docs-link',
};

export const WithMetricUrlAndDocsLink = Template.bind({});
WithMetricUrlAndDocsLink.args = {
  metric: { ...metric, docsLink },
  metricUrl,
  target: 'metric-popover-target-with-metric-url-and-docs-link',
};
