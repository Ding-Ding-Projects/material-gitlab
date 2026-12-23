import { OVERVIEW_STAGE_ID } from '../constants';
import PathNavigation from './path_navigation.vue';

export default {
  component: PathNavigation,
  title: 'analytics/cycle_analytics/components/path_navigation',
  parameters: {
    docs: {
      description: {
        component: 'A stage popover opens when the stage is hovered or focused.',
      },
    },
  },
};

const Template = (args, { argTypes }) => ({
  components: { PathNavigation },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-h-48 gl-p-5">
      <path-navigation v-bind="$props" />
    </div>`,
});

const createStage = (attrs) => ({
  icon: null,
  legend: '',
  value: null,
  selected: false,
  ...attrs,
});

const issueStage = createStage({
  id: 'issue',
  title: 'Issue',
  name: 'issue',
  description: 'Time before an issue gets scheduled',
  metric: '2 days',
  stageCount: 6,
  startEventHtmlDescription: 'Issue <strong>created</strong>',
  endEventHtmlDescription: 'Issue first <strong>added to a board</strong>',
});

const planStage = createStage({
  id: 'plan',
  title: 'Plan',
  name: 'plan',
  description: 'Time before an issue starts implementation',
  metric: '1 day',
  stageCount: 12,
  startEventHtmlDescription: 'Issue first <strong>added to a board</strong>',
  endEventHtmlDescription: 'Issue first <strong>mentioned in a commit</strong>',
});

const codeStage = createStage({
  id: 'code',
  title: 'Code',
  name: 'code',
  description: 'Time until first merge request',
  metric: '3 hours',
  stageCount: 1500,
  startEventHtmlDescription: 'Issue first <strong>mentioned in a commit</strong>',
  endEventHtmlDescription: 'Merge request <strong>created</strong>',
});

export const WithSelectedStage = Template.bind({});
WithSelectedStage.args = {
  stages: [{ ...issueStage, selected: true }, planStage, codeStage],
  selectedStage: issueStage,
};

export const WithStageMedians = Template.bind({});
WithStageMedians.args = { stages: [issueStage, planStage, codeStage] };

export const WithOverviewStage = Template.bind({});
WithOverviewStage.args = {
  stages: [
    createStage({ id: OVERVIEW_STAGE_ID, title: 'Overview', name: 'Overview', selected: true }),
    issueStage,
    planStage,
    codeStage,
  ],
  selectedStage: { id: OVERVIEW_STAGE_ID },
};

export const Loading = Template.bind({});
Loading.args = { loading: true, stages: [] };
