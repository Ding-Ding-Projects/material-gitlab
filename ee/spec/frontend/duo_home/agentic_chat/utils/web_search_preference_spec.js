import { isWebSearchAvailable } from 'ee/duo_home/agentic_chat/utils/web_search_preference';

describe('web_search_preference', () => {
  describe('isWebSearchAvailable', () => {
    it.each`
      webSearchAllowedForGroup | expected
      ${true}                  | ${true}
      ${false}                 | ${false}
      ${undefined}             | ${false}
    `(
      'is $expected when the group grant is $webSearchAllowedForGroup',
      ({ webSearchAllowedForGroup, expected }) => {
        expect(isWebSearchAvailable(webSearchAllowedForGroup)).toBe(expected);
      },
    );
  });
});
