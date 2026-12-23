import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import initSearch from '~/search_settings';
import mount from '~/search_settings/mount';

jest.mock('~/search_settings/mount');

describe('~/search_settings', () => {
  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when js-search-settings-app is available', () => {
    beforeEach(async () => {
      setHTMLFixture('<div class="js-search-settings-app"></div>');

      await initSearch();
    });

    it('initializes search settings', () => {
      expect(mount).toHaveBeenCalled();
    });
  });

  describe('when js-search-settings-app is unavailable', () => {
    beforeEach(async () => {
      await initSearch();
    });

    it('does not initialize search settings', () => {
      expect(mount).not.toHaveBeenCalled();
    });
  });
});
