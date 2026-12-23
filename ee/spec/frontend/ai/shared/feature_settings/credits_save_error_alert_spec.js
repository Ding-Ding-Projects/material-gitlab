import { createAlert } from '~/alert';
import { visitUrl } from '~/lib/utils/url_utility';
import { createCreditsSaveErrorAlert } from 'ee/ai/shared/feature_settings/credits_save_error_alert';

jest.mock('~/alert');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

describe('createCreditsSaveErrorAlert', () => {
  const purchaseCreditsPath = 'https://customers.example.com/purchase_credits';
  const trackedPurchaseCreditsPath = `${purchaseCreditsPath}?ref_source=gated_model_save_error`;
  const title = 'Could not save Claude Opus 5.5';
  const message =
    'This model requires GitLab Credits. Purchase credits or select a different model.';
  const trackingProperties = {
    label: 'claude_opus_5_5',
    property: 'default_model_setting_save_error',
    feature: 'duo_chat',
  };

  let trackEvent;

  const showAlert = (options = {}) =>
    createCreditsSaveErrorAlert({
      modelRef: 'claude_opus_5_5',
      modelName: 'Claude Opus 5.5',
      feature: 'duo_chat',
      purchaseCreditsPath,
      trackEvent,
      ...options,
    });

  beforeEach(() => {
    trackEvent = jest.fn();
    createAlert.mockReturnValue({});
  });

  describe('when there is a purchase credits path', () => {
    beforeEach(() => {
      showAlert();
    });

    it('creates an alert with the credits title and message, and a Purchase credits button', () => {
      expect(createAlert).toHaveBeenCalledWith({
        title,
        message,
        primaryButton: {
          text: 'Purchase credits',
          link: trackedPurchaseCreditsPath,
          clickHandler: expect.any(Function),
        },
      });
    });

    it('tracks one view of the alert', () => {
      expect(trackEvent).toHaveBeenCalledTimes(1);
      expect(trackEvent).toHaveBeenCalledWith('view_gated_model_save_error', trackingProperties);
    });

    describe('when the button is clicked', () => {
      const preventDefault = jest.fn();

      beforeEach(() => {
        createAlert.mock.calls[0][0].primaryButton.clickHandler({ preventDefault });
      });

      it('opens the purchase page in a new tab', () => {
        expect(preventDefault).toHaveBeenCalled();
        expect(visitUrl).toHaveBeenCalledWith(trackedPurchaseCreditsPath, true);
      });

      it('tracks the click', () => {
        expect(trackEvent).toHaveBeenCalledWith(
          'click_gated_model_save_error_purchase_credits',
          trackingProperties,
        );
      });
    });
  });

  describe('when the page has no alert container', () => {
    beforeEach(() => {
      createAlert.mockReturnValue(null);
      showAlert();
    });

    it('does not track a view', () => {
      expect(trackEvent).not.toHaveBeenCalled();
    });
  });

  describe('when there is no purchase credits path', () => {
    beforeEach(() => {
      showAlert({ purchaseCreditsPath: '' });
    });

    it('creates the alert without a button', () => {
      expect(createAlert).toHaveBeenCalledWith({ title, message });
    });

    it('does not track any event', () => {
      expect(trackEvent).not.toHaveBeenCalled();
    });
  });
});
