import { createAlert } from '~/alert';
import { sprintf } from '~/locale';
import { mergeUrlParams, visitUrl } from '~/lib/utils/url_utility';
import {
  EVENT_CLICK_GATED_MODEL_SAVE_ERROR_PURCHASE_CREDITS,
  EVENT_VIEW_GATED_MODEL_SAVE_ERROR,
  GATED_MODEL_SAVE_ERROR_PURCHASE_REF_SOURCE,
  GATED_MODEL_SAVE_ERROR_TRACKING_PROPERTY,
} from 'ee/ai/model_selection/constants';
import {
  PURCHASE_CREDITS_BUTTON_TEXT,
  REQUIRES_CREDITS_SAVE_ERROR_MESSAGE,
  REQUIRES_CREDITS_SAVE_ERROR_TITLE,
} from './constants';

// Shared by the instance and group model selectors so the two surfaces cannot drift apart.
export const createCreditsSaveErrorAlert = ({
  modelRef,
  modelName,
  feature,
  purchaseCreditsPath,
  trackEvent,
}) => {
  const alertOptions = {
    title: sprintf(REQUIRES_CREDITS_SAVE_ERROR_TITLE, { modelName }, false),
    message: REQUIRES_CREDITS_SAVE_ERROR_MESSAGE,
  };

  if (!purchaseCreditsPath) {
    createAlert(alertOptions);
    return;
  }

  const track = (event) =>
    trackEvent(event, {
      label: modelRef,
      property: GATED_MODEL_SAVE_ERROR_TRACKING_PROPERTY,
      feature,
    });
  const link = mergeUrlParams(
    { ref_source: GATED_MODEL_SAVE_ERROR_PURCHASE_REF_SOURCE },
    purchaseCreditsPath,
  );

  const alert = createAlert({
    ...alertOptions,
    primaryButton: {
      text: PURCHASE_CREDITS_BUTTON_TEXT,
      link,
      clickHandler: (event) => {
        // GlAlert's button has no target; open a new tab like the inline link does.
        event.preventDefault();
        visitUrl(link, true);
        track(EVENT_CLICK_GATED_MODEL_SAVE_ERROR_PURCHASE_CREDITS);
      },
    },
  });

  // createAlert returns null when the page has no alert container.
  if (alert) track(EVENT_VIEW_GATED_MODEL_SAVE_ERROR);
};
