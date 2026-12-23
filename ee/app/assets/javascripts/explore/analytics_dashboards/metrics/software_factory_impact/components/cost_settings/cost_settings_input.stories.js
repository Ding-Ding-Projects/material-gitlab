import { COST_INPUT_MODES, COST_INPUT_TYPES } from './constants';
import CostSettingsInput from './cost_settings_input.vue';
import {
  costPerEngineerArgs,
  creditPriceArgs,
  headcountArgs,
  noReferenceArgs,
} from './stories_constants';

export default {
  component: CostSettingsInput,
  title:
    'ee/explore/analytics_dashboards/metrics/software_factory_impact/components/cost_settings/cost_settings_input',
  argTypes: {
    value: {
      description:
        'v-model: `Number|null`. `null` means the reference in prefilled and placeholder default modes.',
    },
    usesReference: {
      description:
        'Suggestion mode only. The form owns this flag; the component shows it as a badge.',
    },
    label: { description: 'Field label' },
    description: { description: 'Help text. The form passes it; the component only renders it.' },
    type: {
      description: 'Decides the formatting and the `$` prefix',
      options: COST_INPUT_TYPES,
      control: 'select',
    },
    mode: { options: COST_INPUT_MODES, control: 'select' },
    reference: {
      description:
        '`{ value, badgeText, actionText, actionAriaLabel?, badgeVariant? }`. The accessible name defaults to `actionText`; the badge variant defaults to `info`, or `warning` in suggestion mode.',
    },
    referenceLoading: { description: 'Disables the input and shows an inline loading icon' },
    referenceLoadingLabel: { description: 'Accessible name for the loading icon' },
    min: { description: 'Minimum allowed amount' },
    invalidFeedback: { description: 'Validation message. The form owns it.' },
    precision: {
      description:
        'Number of decimal places used for display formatting and the input step (default 2).',
    },

    // events
    input: { action: 'input' },
    applyReference: { action: 'apply-reference' },
  },
};

const Template = (args, { argTypes }) => ({
  components: { CostSettingsInput },
  props: Object.keys(argTypes),
  data() {
    return { model: this.value, applied: this.usesReference };
  },
  methods: {
    onInput(amount) {
      this.model = amount;
      this.applied = false;
      this.input?.(amount);
    },
    onApplyReference() {
      if (this.mode === 'suggestion') {
        this.model = this.reference.value;
        this.applied = true;
      } else {
        this.model = null;
      }
      this.applyReference?.();
    },
  },
  template: `
    <div style="max-width: 512px">
      <cost-settings-input
        v-bind="$props"
        :value="model"
        :uses-reference="applied"
        @input="onInput"
        @apply-reference="onApplyReference"
      />
    </div>`,
});

const story = (name, args) => {
  const bound = Template.bind({});
  bound.storyName = name;
  bound.args = args;
  return bound;
};

export const PrefilledCountedValue = story('Prefilled: counted value', {
  ...headcountArgs,
  value: null,
});

export const PrefilledEdited = story('Prefilled: edited', {
  ...headcountArgs,
  description: 'Entered. The count from activity is 42.',
  value: 50,
});

export const Loading = story('Loading', {
  ...headcountArgs,
  value: null,
  reference: null,
  referenceLoading: true,
  referenceLoadingLabel: 'Loading counted value',
  description: 'The count comes from the last 4 weeks of activity.',
});

export const PlaceholderDefaultListPrice = story('Placeholder default: list price', {
  ...creditPriceArgs,
  value: null,
});

export const PlaceholderDefaultEdited = story('Placeholder default: edited', {
  ...creditPriceArgs,
  value: 0.05,
});

export const SuggestionEmpty = story('Suggestion: empty', {
  ...costPerEngineerArgs,
  value: null,
});

export const SuggestionEdited = story('Suggestion: edited', {
  ...costPerEngineerArgs,
  value: 150000,
});

export const SuggestionTypicalFigureApplied = story('Suggestion: typical figure applied', {
  ...costPerEngineerArgs,
  value: 200000,
  usesReference: true,
});

export const NoReferenceValue = story('No reference value', {
  ...noReferenceArgs,
  value: null,
});

export const Invalid = story('Invalid', {
  ...creditPriceArgs,
  value: 0.04567,
  invalidFeedback: 'Too many decimals.',
});
