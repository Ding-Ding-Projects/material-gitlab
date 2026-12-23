import setWindowLocation from 'helpers/set_window_location_helper';
import {
  initAiIntegrationsApp,
  initAnthropicComplianceKeyApp,
  initClaudeIntegrationApp,
  initClaudeSetupApp,
} from 'ee/ai/integrations/index';
import {
  getText,
  registerBootstrappedApp,
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import { getQueryCount } from './handlers';

export const GROUP_PATH = 'my-group';
export const INTEGRATIONS_PATH = `/groups/${GROUP_PATH}/-/automate/integrations`;
export const KEY_PAGE_PATH = `${INTEGRATIONS_PATH}/anthropic-compliance`;
export const AUDIT_EVENTS_PATH = `/groups/${GROUP_PATH}/-/automate/governance?tab=agent-artifacts`;
export const CLAUDE_PATH = `${INTEGRATIONS_PATH}/claude`;
export const CLAUDE_SETUP_PATH = `${CLAUDE_PATH}/setup`;
export const CLAUDE_SETUP_FROM_PAGE_PATH = `${CLAUDE_SETUP_PATH}?from=claude`;
export const CLAUDE_EDIT_PATH = `${CLAUDE_PATH}/edit`;
export const CLAUDE_USERS_PATH = `${CLAUDE_PATH}?tab=connected-users`;

const mountApp = ({ id, dataset, init }) => {
  const el = document.createElement('div');
  el.id = id;
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(init());
};

export const mountIntegrationsPage = ({
  canManage = true,
  auditEventsPath = AUDIT_EVENTS_PATH,
  complianceApiAvailable = true,
  claudeAvailable = false,
  claudeCanManage = true,
} = {}) =>
  mountApp({
    id: 'js-ai-integrations',
    dataset: {
      groupFullPath: GROUP_PATH,
      auditEventsPath,
      keyPagePath: KEY_PAGE_PATH,
      canManage: String(canManage),
      complianceApiAvailable: String(complianceApiAvailable),
      claudeAvailable: String(claudeAvailable),
      claudeCanManage: String(claudeCanManage),
      claudeSetupPath: CLAUDE_SETUP_PATH,
      claudeEditPath: CLAUDE_EDIT_PATH,
      claudeUsersPath: CLAUDE_USERS_PATH,
    },
    init: initAiIntegrationsApp,
  });

export const mountKeyPage = () =>
  mountApp({
    id: 'js-anthropic-compliance-key',
    dataset: { groupFullPath: GROUP_PATH, integrationsPath: INTEGRATIONS_PATH },
    init: initAnthropicComplianceKeyApp,
  });

export const findCard = () => screen.queryByTestId('anthropic-compliance-integration');
export const findStateBadge = () => screen.queryByTestId('anthropic-compliance-state');
export const findEnableButton = () => screen.queryByTestId('anthropic-compliance-enable');
export const findAuditEventsLink = () =>
  screen.queryByTestId('anthropic-compliance-audit-events-link');
export const findActions = () => screen.queryByTestId('anthropic-compliance-actions');
export const findDisabledReason = () =>
  screen.queryByTestId('anthropic-compliance-disabled-reason');
export const findDisabledReasonAction = () =>
  screen.queryByTestId('anthropic-compliance-disabled-reason-action');

export const findClaudeCard = () => screen.queryByTestId('claude-integration');
export const findClaudeStateBadge = () => screen.queryByTestId('claude-integration-state');
export const findClaudeEnableButton = () => screen.queryByTestId('claude-integration-enable');
export const findClaudeActions = () => screen.queryByTestId('claude-integration-actions');

export const findClaudeActionLinks = () =>
  [...findClaudeActions().querySelectorAll('[data-testid="disclosure-dropdown-item"] a')].map(
    (link) => ({ text: getText(link), href: link.getAttribute('href') }),
  );

// The Claude state is read in the browser, so no request marks the card as loaded.
export const mountClaudeIntegrationsPage = async (options) => {
  mountIntegrationsPage({ claudeAvailable: true, ...options });
  await waitForAssertion(() => {
    expect(findClaudeCard()).not.toBeNull();
    expect(findClaudeCard().querySelector('.gl-spinner-container')).toBeNull();
  });
};

export const findClaudePageStateBadge = () => screen.queryByTestId('claude-page-state');
export const findClaudePageActions = () => screen.queryByTestId('claude-page-actions');
export const findClaudePageEnableButton = () => screen.queryByTestId('claude-page-enable');
export const findClaudeAbout = () => screen.queryByTestId('claude-about');
export const findClaudeAccess = () => screen.queryByTestId('claude-access');
export const findClaudeBoundary = () => screen.queryByTestId('claude-boundary');
export const findTabLinks = () => [...document.querySelectorAll('[role="tab"]')];
export const findSelectedTab = () =>
  getText(findTabLinks().find((tab) => tab.getAttribute('aria-selected') === 'true'));

// The Claude state is read in the browser, so the badge is what marks the page as loaded.
// Mounting is setup: call it from `setupBeforeEach`.
export const mountClaudePage = async ({ canManage = true, search = '' } = {}) => {
  setWindowLocation(`${CLAUDE_PATH}${search}`);
  mountApp({
    id: 'js-ai-claude-integration',
    dataset: {
      groupFullPath: GROUP_PATH,
      canManage: String(canManage),
      setupPath: CLAUDE_SETUP_FROM_PAGE_PATH,
      editPath: CLAUDE_EDIT_PATH,
      integrationsPath: INTEGRATIONS_PATH,
    },
    init: initClaudeIntegrationApp,
  });
  await waitForElement(findClaudePageStateBadge);
};

export const findMemberRows = () => screen.queryAllByTestId('claude-member-row');
export const findMemberRow = (name) =>
  findMemberRows().find((row) => getText(row).includes(name)) ?? null;
export const findInMemberRow = (name, testId) =>
  findMemberRow(name)?.querySelector(`[data-testid="${testId}"]`) ?? null;
export const findMemberAccessOff = () => screen.queryByTestId('claude-member-access-off');
export const findMembersBulkBar = () => screen.queryByTestId('claude-members-bulk-bar');

// The members are read in the browser, so the first row is what marks the list as loaded.
// Mounting is setup: call it from `setupBeforeEach`.
export const mountClaudeMemberAccess = async ({ search = '', ...options } = {}) => {
  await mountClaudePage({ search: `?tab=connected-users${search}`, ...options });
  await waitForElement(() => findMemberRows()[0] ?? null);
};

export const findClaudeSetupForm = () => screen.queryByTestId('claude-configuration-form');
export const findClaudeSetupBoundary = () => screen.queryByTestId('claude-configuration-boundary');
export const findClaudeSetupSubmit = () => screen.queryByTestId('claude-configuration-submit');
export const findClaudeSetupCancel = () => screen.queryByTestId('claude-configuration-cancel');
export const findClaudeSetupError = () => screen.queryByTestId('claude-configuration-error');

// Does not wait for the form: a group with Claude already on never shows it.
// Mounting is setup: call it from `setupBeforeEach`.
export const mountClaudeSetupPage = ({ returnPath = INTEGRATIONS_PATH } = {}) => {
  setWindowLocation(CLAUDE_SETUP_PATH);
  mountApp({
    id: 'js-ai-claude-setup',
    dataset: { groupFullPath: GROUP_PATH, returnPath, claudePath: CLAUDE_PATH },
    init: initClaudeSetupApp,
  });
};

// The card shows a spinner until the integration query has answered.
export const waitForCardToLoad = () =>
  waitForAssertion(() => {
    expect(getQueryCount()).toBeGreaterThan(0);
    expect(findCard()).not.toBeNull();
    expect(findCard().querySelector('.gl-spinner-container')).toBeNull();
  });

// Mounting is setup: call it from `setupBeforeEach`.
export const mountLoadedIntegrationsPage = async (options) => {
  mountIntegrationsPage(options);
  await waitForCardToLoad();
};

export const openActions = async (findMenu = findActions) => {
  const toggle = findMenu().querySelector('button');

  toggle.click();

  await waitForAssertion(() => {
    expect(toggle.getAttribute('aria-expanded')).toBe('true');
  });
};

const ACTION_ITEM = '[data-testid="disclosure-dropdown-item"]';

export const findActionTexts = (findMenu = findActions) =>
  [...findMenu().querySelectorAll(ACTION_ITEM)].map((el) => getText(el));

export const clickAction = (text, findMenu = findActions) => {
  const item = [...findMenu().querySelectorAll(ACTION_ITEM)].find((el) => getText(el) === text);

  (item.querySelector('button, a') ?? item).click();
};

// Our GlModal has no `confirm-ok-button` test id, so `waitForModalConfirm` cannot find it.
// The `show` class marks the modal as clickable.
export const findOpenModal = () => document.querySelector('.modal.show');
const findModalAction = (name) => () =>
  findOpenModal()?.querySelector(`.js-modal-action-${name}`) ?? null;

export const confirmRemoval = () => waitAndClick(findModalAction('primary'));

export const findClaudeDisableError = () => screen.queryByTestId('claude-disable-modal-error');
export const findAlerts = () => [...document.querySelectorAll('[role="alert"]')];

export const askToDisableClaude = async (findMenu) => {
  await openActions(findMenu);
  clickAction('Disable integration', findMenu);
  await waitForElement(findOpenModal);
};
export const confirmDisablingClaude = confirmRemoval;
export const cancelDisablingClaude = () => waitAndClick(findModalAction('cancel'));

export const findHeading = () => screen.queryByTestId('page-heading');
export const findKeyInput = () => screen.queryByLabelText('API key');
export const findSubmitButton = () => screen.queryByTestId('anthropic-compliance-key-submit');
export const findKeyError = () => screen.queryByTestId('anthropic-compliance-key-error');
export const findSavedKeyNote = () => screen.queryByTestId('anthropic-compliance-key-saved');

// Mounting is setup: call it from `setupBeforeEach`.
export const mountLoadedKeyPage = async () => {
  mountKeyPage();
  await waitForElement(findKeyInput);
};
