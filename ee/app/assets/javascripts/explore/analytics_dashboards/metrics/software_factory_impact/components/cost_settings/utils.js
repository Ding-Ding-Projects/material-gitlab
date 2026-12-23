import { isNumeric } from '~/lib/utils/number_utils';
import { formatNumber } from '~/locale';
import { COST_INPUT_TYPE_CURRENCY, COST_INPUT_TYPE_NUMBER, DEFAULT_PRECISION } from './constants';

const CURRENCY_MIN_FRACTION_DIGITS = 2;

/**
 * Formats an amount without grouping or a localized decimal separator for a native number input.
 */
export const formatCostAmount = (
  amount,
  { precision = DEFAULT_PRECISION, type = COST_INPUT_TYPE_NUMBER } = {},
) => {
  if (!isNumeric(amount)) return '';

  // Intl throws a RangeError when the minimum exceeds the maximum.
  const minimumFractionDigits =
    type === COST_INPUT_TYPE_CURRENCY ? Math.min(CURRENCY_MIN_FRACTION_DIGITS, precision) : 0;

  return formatNumber(
    Number(amount),
    { useGrouping: false, minimumFractionDigits, maximumFractionDigits: precision },
    'en-US',
  );
};
