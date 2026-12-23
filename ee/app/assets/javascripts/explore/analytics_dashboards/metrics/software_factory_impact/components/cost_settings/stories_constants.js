/* eslint-disable @gitlab/require-i18n-strings */
import {
  COST_INPUT_MODE_NO_REFERENCE,
  COST_INPUT_MODE_PLACEHOLDER_DEFAULT,
  COST_INPUT_MODE_PREFILLED,
  COST_INPUT_MODE_SUGGESTION,
  COST_INPUT_TYPE_CURRENCY,
  COST_INPUT_TYPE_NUMBER,
} from './constants';

export const headcountReference = {
  value: 42,
  badgeText: '',
  actionText: 'Use counted value',
  actionAriaLabel: 'Use counted value for engineering headcount',
};

export const creditPriceReference = {
  value: 0.04,
  badgeText: 'List price',
  badgeVariant: 'neutral',
  actionText: '',
};

export const costPerEngineerReference = {
  value: 200000,
  badgeText: 'Typical figure',
  actionText: 'Use a typical figure',
  actionAriaLabel: 'Use a typical figure for cost per engineer',
};

export const headcountArgs = {
  label: 'Engineering headcount',
  description:
    'Counted: 42 people authored, approved or merged a merge request in the last 4 weeks.',
  type: COST_INPUT_TYPE_NUMBER,
  min: 0,
  precision: 0,
  mode: COST_INPUT_MODE_PREFILLED,
  reference: headcountReference,
};

export const creditPriceArgs = {
  label: 'Credit price',
  description: 'Price of one GitLab Credit. Leave empty to use the list price.',
  type: COST_INPUT_TYPE_CURRENCY,
  min: 0,
  mode: COST_INPUT_MODE_PLACEHOLDER_DEFAULT,
  precision: 4,
  reference: creditPriceReference,
};

export const costPerEngineerArgs = {
  label: 'Cost per engineer',
  description: 'Yearly cost of one engineer.',
  type: COST_INPUT_TYPE_CURRENCY,
  min: 0,
  mode: COST_INPUT_MODE_SUGGESTION,
  reference: costPerEngineerReference,
};

export const noReferenceArgs = {
  label: 'Spend outside GitLab',
  description: 'Yearly spend on other developer tools.',
  type: COST_INPUT_TYPE_CURRENCY,
  min: 0,
  mode: COST_INPUT_MODE_NO_REFERENCE,
};
