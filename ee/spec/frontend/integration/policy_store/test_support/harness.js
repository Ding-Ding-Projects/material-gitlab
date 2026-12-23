import createDefaultClient from '~/lib/graphql';
import { hostServices } from 'ee/policy_store/init_mount';

// Re-exported, not copied: these share state with the global integration test_setup.js teardown.

// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/29
export { registerBootstrappedApp } from 'ee_jest/integration/helpers/test_helpers';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/26
export { default as setWindowLocation } from 'helpers/set_window_location_helper';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/30
export { ignoreConsoleMessages } from 'helpers/console_watcher';

/**
 * Plays the host, as a standalone development host would. The monolith's client and services
 * stand in until a package replaces them.
 *
 * @param {Object} pageFacts
 * @param {Object} pageFacts.context - `{ resources, basePath }`, as the view writes it.
 * @param {Object} pageFacts.props - The entry's props, as the view writes them.
 * @param {Object} [pageFacts.features] - Flags to turn on, by YAML definition name.
 * @returns {Object} Frozen MountProps.
 */
export const buildMountProps = ({ context, props, features = {} }) =>
  Object.freeze({
    context: Object.freeze(context),
    clients: Object.freeze({ graphql: createDefaultClient() }),
    props: Object.freeze(props),
    features: Object.freeze({ ai_agent_tool_call_policies: false, ...features }),
    preferences: Object.freeze({ locale: 'en', theme: 'light' }),
    services: Object.freeze(hostServices()),
  });
