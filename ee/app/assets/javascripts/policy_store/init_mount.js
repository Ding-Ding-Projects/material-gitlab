import createDefaultClient from '~/lib/graphql';
import { darkModeEnabled } from '~/lib/utils/color_utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { InternalEvents } from '~/tracking';

// The host side of the mount contract: reads the page and gon, and supplies the client,
// Sentry and tracking that a mounted entry receives. See README.md.

export const hostFeatures = () => ({
  ai_agent_tool_call_policies: Boolean(window.gon?.features?.aiAgentToolCallPolicies),
});

export const hostServices = () => ({
  reportError: (error, context) => Sentry.captureException(error, context),
  track: (event, data) => InternalEvents.trackEvent(event, data),
});

const hostPreferences = () => ({
  locale: document.documentElement.lang,
  theme: darkModeEnabled() ? 'dark' : 'light',
});

/**
 * Completes the page facts the view wrote in `data-mount-props` into MountProps and mounts.
 *
 * @param {HTMLElement} el - The mount element.
 * @param {Function} mount - The entry's `mount(el, mountProps)`.
 * @returns {Object|null} What `mount` returns, or `null` without an element.
 */
export default (el, mount) => {
  if (!el) return null;

  const { context, props } = JSON.parse(el.dataset.mountProps);

  const mountProps = {
    context,
    clients: { graphql: createDefaultClient() },
    props,
    features: hostFeatures(),
    preferences: hostPreferences(),
    services: hostServices(),
  };

  Object.values(mountProps).forEach((value) => Object.freeze(value));

  return mount(el, Object.freeze(mountProps));
};
