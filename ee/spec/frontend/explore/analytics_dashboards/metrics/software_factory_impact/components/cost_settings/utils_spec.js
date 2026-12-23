import { formatCostAmount } from 'ee/explore/analytics_dashboards/metrics/software_factory_impact/components/cost_settings/utils';

describe('cost settings utils', () => {
  describe('formatCostAmount', () => {
    it.each`
      amount       | type          | precision    | expected
      ${42}        | ${'number'}   | ${undefined} | ${'42'}
      ${42.5}      | ${'number'}   | ${undefined} | ${'42.5'}
      ${1234567}   | ${'number'}   | ${undefined} | ${'1234567'}
      ${1.23456}   | ${undefined}  | ${undefined} | ${'1.23'}
      ${200000}    | ${'currency'} | ${2}         | ${'200000.00'}
      ${1234567.5} | ${'currency'} | ${2}         | ${'1234567.50'}
      ${0.04}      | ${'currency'} | ${4}         | ${'0.04'}
      ${0.0412}    | ${'currency'} | ${4}         | ${'0.0412'}
      ${5}         | ${'currency'} | ${0}         | ${'5'}
      ${5}         | ${'currency'} | ${1}         | ${'5.0'}
    `(
      'formats $amount as $expected ($type, precision $precision)',
      ({ amount, type, precision, expected }) => {
        const formatted = formatCostAmount(amount, { type, precision });
        const input = document.createElement('input');
        input.type = 'number';
        input.value = formatted;

        expect(formatted).toBe(expected);
        expect(input.valueAsNumber).toBe(Number(expected));
      },
    );

    it.each([null, undefined, NaN, 'abc'])('returns an empty string for %p', (amount) => {
      expect(formatCostAmount(amount, { type: 'currency' })).toBe('');
    });
  });
});
