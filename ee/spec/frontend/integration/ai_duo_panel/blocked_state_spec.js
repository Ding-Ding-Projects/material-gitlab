import { waitForElement } from 'ee_jest/integration/helpers/test_helpers';
import { SIDE_PANEL_ROUTE_CONTEXT } from 'ee/ai/duo_agents_platform/constants';
import { AGENTIC_CHAT_HISTORY_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';
import { getStorageKey, saveRouteState } from 'ee/ai/duo_agents_platform/utils/navigation_state';
import {
  buildChatConfiguration,
  findDuoChatMfe,
  findDuoDisabledToggle,
  findThreadListPanel,
  mountAISidebar,
  setupDuoChatTest,
  teardownDuoChatTest,
} from './test_support/test_setup';

// The blocked view itself, with its explanation and the link to Duo settings,
// renders inside the Duo Chat micro-frontend.
//
// That the panel stays in whatever open/closed state the user left it in across
// a reload is covered by panel_visibility_persistence_spec.js.

const DUO_SETTINGS_PATH = '/my-group/my-project/-/settings/gitlab_duo';

describe('AI panel when GitLab Duo is turned off for the container', () => {
  const mountBlockedPanel = () =>
    mountAISidebar({
      chatConfiguration: buildChatConfiguration({
        defaultProps: {
          isDuoDisabled: true,
          chatDisabledReason: 'project',
          shouldShowBlockedState: true,
          containerType: 'project',
          duoSettingsPath: DUO_SETTINGS_PATH,
        },
      }),
    });

  beforeEach(setupDuoChatTest);

  afterEach(() => teardownDuoChatTest());

  it('offers the blocked-state toggle instead of the usual chat tabs', async () => {
    mountBlockedPanel();

    await waitForElement(findDuoDisabledToggle);
  });

  // The startup path, which no click reaches: the user was on the History tab
  // when Duo was turned off, so `restoreLastRoute` has to send the restored
  // session to the blocked route, which redirects to the MFE, instead of
  // replaying the saved route. The MFE mount only renders on the MFE route.
  it('sends a restored session to the blocked state instead of the saved route', async () => {
    saveRouteState({ name: AGENTIC_CHAT_HISTORY_ROUTE }, getStorageKey(SIDE_PANEL_ROUTE_CONTEXT));

    mountBlockedPanel();

    await waitForElement(findDuoChatMfe);

    expect(findThreadListPanel()).toBe(null);
  });
});
