import ComparisonChartLabels from './comparison_chart_labels.vue';

export default {
  component: ComparisonChartLabels,
  title: 'ee/explore/analytics_dashboards/metrics/components/comparison_chart_labels',
};

const Template = (args, { argTypes }) => ({
  components: { ComparisonChartLabels },
  props: Object.keys(argTypes),
  // The padding leaves room for the popover, which opens below the button.
  template: `
    <div class="gl-pb-10">
      <comparison-chart-labels v-bind="$props" />
    </div>`,
});

const webPath = '/gitlab-org/gitlab';

const labels = [
  { id: 'gid://gitlab/GroupLabel/1', title: 'bug', color: '#c91c00' },
  { id: 'gid://gitlab/GroupLabel/3', title: 'workflow::in progress', color: '#108548' },
  { id: 'gid://gitlab/GroupLabel/2', title: 'frontend', color: '#1f75cb' },
  { id: 'gid://gitlab/GroupLabel/4', title: 'group::optimize', color: '#8e44ad' },
  { id: 'gid://gitlab/GroupLabel/5', title: 'type::maintenance', color: '#f0ad4e' },
];

export const FewLabels = Template.bind({});
FewLabels.args = {
  labels: labels.slice(0, 2),
  webPath,
};

export const ManyLabels = Template.bind({});
ManyLabels.args = {
  labels,
  webPath,
};

export const ManyLabelsPopoverOpen = Template.bind({});
ManyLabelsPopoverOpen.args = {
  labels,
  webPath,
};

const waitUntil = async (condition, timeout = 5000) => {
  const start = Date.now();
  while (!condition()) {
    if (Date.now() - start > timeout) throw new Error('Timed out waiting for condition');
    // eslint-disable-next-line no-await-in-loop
    await new Promise((resolve) => {
      setTimeout(resolve, 50);
    });
  }
};

// focus() only opens the popover when the page has focus, so hover the button instead.
// The popover renders outside the story's canvas.
ManyLabelsPopoverOpen.play = async ({ canvasElement }) => {
  canvasElement.querySelector('button').dispatchEvent(new MouseEvent('mouseenter'));

  await waitUntil(() => document.querySelector('.popover')?.textContent.includes('frontend'));
};
