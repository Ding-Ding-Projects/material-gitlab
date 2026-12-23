import { formatTimezone } from 'ee/security_orchestration/vendor/utils/date_format_utility';

describe('formatTimezone', () => {
  it.each`
    offset       | expected
    ${-32400}    | ${'[UTC-9] Tokyo'}
    ${'-12600'}  | ${'[UTC-3.5] Tokyo'}
    ${0}         | ${'[UTC 0] Tokyo'}
    ${'10800'}   | ${'[UTC+3] Tokyo'}
    ${19800}     | ${'[UTC+5.5] Tokyo'}
    ${[]}        | ${'[UTC 0] Tokyo'}
    ${{}}        | ${'[UTC 0] Tokyo'}
    ${true}      | ${'[UTC 0] Tokyo'}
    ${null}      | ${'[UTC 0] Tokyo'}
    ${undefined} | ${'[UTC 0] Tokyo'}
  `('returns $expected given offset $offset', ({ offset, expected }) => {
    expect(formatTimezone({ offset, name: 'Tokyo' })).toBe(expected);
  });
});
