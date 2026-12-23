import { getText, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { visitUrl } from '~/lib/utils/url_utility';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_EDIT_PATH,
  CLAUDE_SETUP_FROM_PAGE_PATH,
  GROUP_PATH,
  INTEGRATIONS_PATH,
  askToDisableClaude,
  cancelDisablingClaude,
  confirmDisablingClaude,
  findActionTexts,
  findAlerts,
  findClaudeAbout,
  findClaudeAccess,
  findClaudeBoundary,
  findClaudeDisableError,
  findClaudePageActions,
  findClaudePageEnableButton,
  findClaudePageStateBadge,
  findOpenModal,
  findSelectedTab,
  findTabLinks,
  mountClaudePage,
} from './test_setup';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

const storedIntegrations = () => JSON.parse(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY));

const storeIntegration = (integration, groupPath = GROUP_PATH) =>
  localStorage.setItem(
    CLAUDE_INTEGRATION_STORAGE_KEY,
    JSON.stringify({ [groupPath]: integration }),
  );

describe('Claude page', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
    visitUrl.mockClear();
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when Claude is enabled for the group', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true });
      await mountClaudePage();
    });

    it('shows Claude as active, with how it is set up', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Active');
      expect(getText(findClaudeAbout())).toContain('GitLab MCP server');
      expect(getText(findClaudeAccess())).toContain('Every member of this group');
      expect(getText(findClaudeBoundary())).toContain('All groups and projects');
    });

    it('opens on the configuration, beside a tab for member access', () => {
      expect(findTabLinks().map((tab) => getText(tab))).toEqual(['Configuration', 'Member access']);
      expect(findSelectedTab()).toBe('Configuration');
    });

    it('links to the configuration form from the menu', async () => {
      const toggle = findClaudePageActions().querySelector('button');

      toggle.click();

      await waitForAssertion(() => {
        expect(toggle.getAttribute('aria-expanded')).toBe('true');
      });
      expect(
        [
          ...findClaudePageActions().querySelectorAll('[data-testid="disclosure-dropdown-item"] a'),
        ].map((link) => ({ text: getText(link), href: link.getAttribute('href') })),
      ).toEqual([{ text: 'Edit configuration', href: CLAUDE_EDIT_PATH }]);
      expect(findActionTexts(findClaudePageActions)).toEqual([
        'Edit configuration',
        'Disable integration',
      ]);
    });

    it('keeps the chosen tab in the URL', async () => {
      findTabLinks()[1].click();

      await waitForAssertion(() => {
        expect(findSelectedTab()).toBe('Member access');
      });
      expect(window.location.search).toBe('?tab=connected-users');
    });
  });

  describe('when the Owner asks to disable Claude', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true, boundary: 'DENY' });
      await mountClaudePage();
    });

    beforeEach(async () => {
      await askToDisableClaude(findClaudePageActions);
    });

    it('asks for confirmation first, changing nothing', () => {
      expect(getText(findOpenModal())).toContain('Disable the Claude integration?');
      expect(storedIntegrations()).toEqual({
        [GROUP_PATH]: { enabled: true, boundary: 'DENY' },
      });
      expect(visitUrl).not.toHaveBeenCalled();
    });

    it('turns Claude off once confirmed and leaves for the integrations page', async () => {
      await confirmDisablingClaude();

      await waitForAssertion(() => {
        expect(visitUrl).toHaveBeenCalledWith(INTEGRATIONS_PATH);
      });
      expect(visitUrl).toHaveBeenCalledTimes(1);
      await waitForAssertion(() => {
        expect(
          findOpenModal().querySelector('.js-modal-action-cancel').getAttribute('aria-disabled'),
        ).toBe('true');
      });
      expect(findOpenModal().querySelector('.js-modal-action-primary .gl-spinner')).not.toBeNull();
      expect(storedIntegrations()).toEqual({
        [GROUP_PATH]: { enabled: false, boundary: 'DENY' },
      });
      expect(findClaudeDisableError()).toBeNull();
    });

    it('stays on the page with Claude on after a cancel', async () => {
      await cancelDisablingClaude();

      await waitForAssertion(() => {
        expect(findOpenModal()).toBeNull();
      });
      expect(getText(findClaudePageStateBadge())).toBe('Active');
      expect(visitUrl).not.toHaveBeenCalled();
      await waitForAssertion(() => {
        expect(document.activeElement).toBe(findClaudePageActions().querySelector('button'));
      });
    });

    describe('when the browser refuses to store the change', () => {
      beforeEach(async () => {
        jest.spyOn(Storage.prototype, 'setItem').mockImplementationOnce(() => {
          throw new Error('QuotaExceededError');
        });

        await confirmDisablingClaude();
        await waitForAssertion(() => {
          expect(findClaudeDisableError()).not.toBeNull();
        });
      });

      it('keeps the confirmation open with the only error, and stays on the page with Claude on', () => {
        expect(findOpenModal().contains(findClaudeDisableError())).toBe(true);
        expect(getText(findClaudeDisableError())).toBe('Could not disable Claude. Try again.');
        expect(findAlerts()).toEqual([findClaudeDisableError()]);
        expect(document.activeElement).toBe(findClaudeDisableError());
        expect(getText(findClaudePageStateBadge())).toBe('Active');
        expect(visitUrl).not.toHaveBeenCalled();
      });

      it('turns Claude off on a second confirmation and leaves for the integrations page', async () => {
        await confirmDisablingClaude();

        await waitForAssertion(() => {
          expect(visitUrl).toHaveBeenCalledWith(INTEGRATIONS_PATH);
        });
        expect(findClaudeDisableError()).toBeNull();
        expect(storedIntegrations()).toEqual({
          [GROUP_PATH]: { enabled: false, boundary: 'DENY' },
        });
      });

      it('closes on a cancel, with focus back on the menu', async () => {
        await cancelDisablingClaude();

        await waitForAssertion(() => {
          expect(findOpenModal()).toBeNull();
        });
        await waitForAssertion(() => {
          expect(findAlerts()).toEqual([]);
          expect(document.activeElement).toBe(findClaudePageActions().querySelector('button'));
        });
      });
    });
  });

  describe('when the page is opened on member access', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true });
      await mountClaudePage({ search: '?tab=connected-users' });
    });

    it('opens on member access, with the state still in the header', async () => {
      await waitForAssertion(() => {
        expect(findSelectedTab()).toBe('Member access');
      });
      expect(getText(findClaudePageStateBadge())).toBe('Active');
    });
  });

  describe.each(['?tab=', '?tab=unknown', '?tab[]=connected-users'])(
    'when the page is opened with %s',
    (search) => {
      setupBeforeEach(async () => {
        storeIntegration({ enabled: true });
        await mountClaudePage({ search });
      });

      it('opens on the configuration', () => {
        expect(findSelectedTab()).toBe('Configuration');
      });
    },
  );

  describe('when Claude is not enabled', () => {
    setupBeforeEach(async () => {
      await mountClaudePage();
    });

    it('shows Claude as inactive, with only what the integration is', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Inactive');
      expect(findClaudeAbout()).not.toBeNull();
      expect(findClaudeAccess()).toBeNull();
    });

    it('offers to enable it on the setup page, without a menu', () => {
      expect(findClaudePageEnableButton().getAttribute('href')).toBe(CLAUDE_SETUP_FROM_PAGE_PATH);
      expect(findClaudePageActions()).toBeNull();
    });
  });

  describe('when Claude is enabled for another group only', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true }, 'other-group');
      await mountClaudePage();
    });

    it('shows Claude as inactive', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Inactive');
    });
  });

  describe('when the user cannot manage Claude', () => {
    describe('and Claude is enabled for the group', () => {
      setupBeforeEach(async () => {
        storeIntegration({ enabled: true });
        await mountClaudePage({ canManage: false });
      });

      it('shows the state and the configuration, without a menu', () => {
        expect(getText(findClaudePageStateBadge())).toBe('Active');
        expect(findClaudeAccess()).not.toBeNull();
        expect(findClaudePageActions()).toBeNull();
      });
    });

    describe('and Claude is not enabled', () => {
      setupBeforeEach(async () => {
        await mountClaudePage({ canManage: false });
      });

      it('shows Claude as inactive, without the Enable button', () => {
        expect(getText(findClaudePageStateBadge())).toBe('Inactive');
        expect(findClaudePageEnableButton()).toBeNull();
      });
    });
  });
});
