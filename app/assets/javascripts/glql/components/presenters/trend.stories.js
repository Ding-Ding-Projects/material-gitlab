import {
  dashboardThemeArgTypes,
  withDashboardTheme,
} from '~/explore/analytics_dashboards/stories_decorators';
import TrendPresenter from './trend.vue';

export default {
  component: TrendPresenter,
  title: 'glql/components/presenters/trend',
  decorators: [withDashboardTheme()],
  argTypes: {
    ...dashboardThemeArgTypes,
    data: {
      control: false,
      description:
        'Trend presentation for a row: `{ text, variant, metaIcon, metaTooltip }`, `{}` when unknown, or `{ pending: true }`.',
    },
  },
};

const Template = (args, { argTypes }) => ({
  components: { TrendPresenter },
  props: Object.keys(argTypes),
  template: '<trend-presenter :data="data" />',
});

// The badge shows the unsigned percentage. The arrow and the tooltip carry the direction.
export const Up = Template.bind({});
Up.args = {
  data: {
    text: '12%',
    variant: 'success',
    metaIcon: 'arrow-up',
    metaTooltip: 'Up 12% from 50 in the previous period',
  },
};

// Down is the bad direction for a count, so the badge is red.
export const Down = Template.bind({});
Down.args = {
  data: {
    text: '22.5%',
    variant: 'danger',
    metaIcon: 'arrow-down',
    metaTooltip: 'Down 22.5% from 40 in the previous period',
  },
};

export const NeutralZeroPercent = Template.bind({});
NeutralZeroPercent.args = {
  data: {
    text: '0%',
    variant: 'neutral',
    metaIcon: null,
    metaTooltip: 'No change from 50 in the previous period',
  },
};

// A move from zero has no percentage, so the badge reads as new and stays neutral.
export const New = Template.bind({});
New.args = {
  data: {
    text: 'New',
    variant: 'neutral',
    metaIcon: 'arrow-up',
    metaTooltip: 'Up from 0 in the previous period',
  },
};

// The row has no counterpart in the previous period, so its change is unknown.
export const Unknown = Template.bind({});
Unknown.args = {
  data: {},
};

// The previous period has not loaded yet, so a skeleton stands in for the badge.
export const Pending = Template.bind({});
Pending.args = {
  data: { pending: true },
};
