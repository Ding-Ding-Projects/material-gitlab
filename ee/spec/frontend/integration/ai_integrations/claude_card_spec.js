import { getText, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_EDIT_PATH,
  CLAUDE_SETUP_PATH,
  CLAUDE_USERS_PATH,
  GROUP_PATH,
  askToDisableClaude,
  cancelDisablingClaude,
  confirmDisablingClaude,
  findActionTexts,
  findAlerts,
  findCard,
  findClaudeActionLinks,
  findClaudeActions,
  findClaudeCard,
  findClaudeDisableError,
  findClaudeEnableButton,
  findClaudeStateBadge,
  findOpenModal,
  mountClaudeIntegrationsPage,
  mountLoadedIntegrationsPage,
} from './test_setup';

const storedIntegrations = () => JSON.parse(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY));
const waitForNoModal = () =>
  waitForAssertion(() => {
    expect(findOpenModal()).toBeNull();
  });

describe('Claude card on the AI Integrations page', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when Claude is not available', () => {
    setupBeforeEach(async () => {
      await mountLoadedIntegrationsPage();
    });

    it('shows only the Compliance API card', () => {
      expect(findCard()).not.toBeNull();
      expect(findClaudeCard()).toBeNull();
    });
  });

  describe('when Claude is available and not enabled', () => {
    setupBeforeEach(async () => {
      await mountClaudeIntegrationsPage();
    });

    it('shows Claude as inactive and offers to enable it on the setup page', () => {
      expect(getText(findClaudeStateBadge())).toBe('Inactive');
      expect(findClaudeEnableButton().getAttribute('href')).toBe(CLAUDE_SETUP_PATH);
      expect(findClaudeActions()).toBeNull();
    });

    it('keeps the Compliance API card beside it', () => {
      expect(findCard()).not.toBeNull();
    });
  });

  describe('when Claude is enabled for the group', () => {
    setupBeforeEach(async () => {
      localStorage.setItem(
        CLAUDE_INTEGRATION_STORAGE_KEY,
        JSON.stringify({ [GROUP_PATH]: { enabled: true } }),
      );
      await mountClaudeIntegrationsPage();
    });

    it('shows Claude as active, without the Enable button', () => {
      expect(getText(findClaudeStateBadge())).toBe('Active');
      expect(findClaudeEnableButton()).toBeNull();
    });

    it('links to the configuration and member access from the menu', async () => {
      const toggle = findClaudeActions().querySelector('button');

      toggle.click();

      await waitForAssertion(() => {
        expect(toggle.getAttribute('aria-expanded')).toBe('true');
      });
      expect(findClaudeActionLinks()).toEqual([
        { text: 'Edit configuration', href: CLAUDE_EDIT_PATH },
        { text: 'Manage member access', href: CLAUDE_USERS_PATH },
      ]);
      expect(findActionTexts(findClaudeActions)).toEqual([
        'Edit configuration',
        'Manage member access',
        'Disable integration',
      ]);
    });
  });

  describe('when the Owner asks to disable Claude', () => {
    setupBeforeEach(async () => {
      localStorage.setItem(
        CLAUDE_INTEGRATION_STORAGE_KEY,
        JSON.stringify({
          [GROUP_PATH]: { enabled: true, boundary: 'DENY' },
          'other-group': { enabled: true, boundary: 'ALL' },
        }),
      );
      await mountClaudeIntegrationsPage();
    });

    beforeEach(async () => {
      await askToDisableClaude(findClaudeActions);
    });

    it('asks for confirmation first, changing nothing', () => {
      expect(getText(findOpenModal())).toContain('Disable the Claude integration?');
      expect(getText(findClaudeStateBadge())).toBe('Active');
      expect(storedIntegrations()[GROUP_PATH].enabled).toBe(true);
    });

    it('turns Claude off once confirmed, keeping its boundary and the other cards', async () => {
      const complianceCard = getText(findCard());

      await confirmDisablingClaude();

      await waitForAssertion(() => {
        expect(getText(findClaudeStateBadge())).toBe('Inactive');
      });
      expect(findClaudeEnableButton().getAttribute('href')).toBe(CLAUDE_SETUP_PATH);
      expect(findClaudeActions()).toBeNull();
      expect(findClaudeDisableError()).toBeNull();
      expect(storedIntegrations()).toEqual({
        [GROUP_PATH]: { enabled: false, boundary: 'DENY' },
        'other-group': { enabled: true, boundary: 'ALL' },
      });
      expect(getText(findCard())).toBe(complianceCard);
    });

    it('moves focus to the Enable button once the confirmation is gone', async () => {
      await confirmDisablingClaude();
      await waitForNoModal();

      await waitForAssertion(() => {
        expect(document.activeElement).toBe(findClaudeEnableButton());
      });
    });

    it('turns Claude off once on a double confirmation', async () => {
      const setItem = jest.spyOn(Storage.prototype, 'setItem');
      const confirm = findOpenModal().querySelector('.js-modal-action-primary');

      confirm.click();
      confirm.click();

      await waitForAssertion(() => {
        expect(getText(findClaudeStateBadge())).toBe('Inactive');
      });
      expect(setItem).toHaveBeenCalledTimes(1);
    });

    it('leaves Claude on after a cancel, with focus back on the menu', async () => {
      await cancelDisablingClaude();
      await waitForNoModal();

      expect(getText(findClaudeStateBadge())).toBe('Active');
      expect(storedIntegrations()[GROUP_PATH]).toEqual({
        enabled: true,
        boundary: 'DENY',
      });
      await waitForAssertion(() => {
        expect(document.activeElement).toBe(findClaudeActions().querySelector('button'));
      });
    });

    describe('when the browser refuses to store the change', () => {
      const refuseToStoreOnce = () =>
        jest.spyOn(Storage.prototype, 'setItem').mockImplementationOnce(() => {
          throw new Error('QuotaExceededError');
        });

      beforeEach(async () => {
        refuseToStoreOnce();

        await confirmDisablingClaude();
        await waitForAssertion(() => {
          expect(findClaudeDisableError()).not.toBeNull();
        });
      });

      it('keeps the confirmation open with the only error, and leaves Claude on', () => {
        expect(findOpenModal().contains(findClaudeDisableError())).toBe(true);
        expect(getText(findClaudeDisableError())).toBe('Could not disable Claude. Try again.');
        expect(findAlerts()).toEqual([findClaudeDisableError()]);
        expect(document.activeElement).toBe(findClaudeDisableError());
        expect(getText(findClaudeStateBadge())).toBe('Active');
        expect(storedIntegrations()[GROUP_PATH].enabled).toBe(true);
      });

      it('turns Claude off on a second confirmation', async () => {
        await confirmDisablingClaude();

        await waitForAssertion(() => {
          expect(getText(findClaudeStateBadge())).toBe('Inactive');
        });
        await waitForAssertion(() => {
          expect(findOpenModal()).toBeNull();
          expect(findAlerts()).toEqual([]);
        });
      });

      describe('and the browser refuses the second confirmation too', () => {
        let firstError;

        beforeEach(async () => {
          refuseToStoreOnce();
          firstError = findClaudeDisableError();

          await confirmDisablingClaude();
        });

        it('shows the error again, with Claude still on', async () => {
          await waitForAssertion(() => {
            expect(findClaudeDisableError()).not.toBeNull();
            expect(findClaudeDisableError()).not.toBe(firstError);
          });
          expect(getText(findClaudeStateBadge())).toBe('Active');
        });
      });

      describe('and the Owner cancels', () => {
        beforeEach(async () => {
          await cancelDisablingClaude();
          await waitForNoModal();
        });

        it('leaves no error behind, with focus back on the menu', async () => {
          await waitForAssertion(() => {
            expect(findAlerts()).toEqual([]);
            expect(document.activeElement).toBe(findClaudeActions().querySelector('button'));
          });
        });

        it('asks again without the error', async () => {
          await askToDisableClaude(findClaudeActions);

          expect(findClaudeDisableError()).toBeNull();
        });
      });
    });
  });

  describe('when the user cannot manage Claude', () => {
    describe('and Claude is not enabled', () => {
      setupBeforeEach(async () => {
        await mountClaudeIntegrationsPage({ claudeCanManage: false });
      });

      it('shows Claude as inactive, without the Enable button', () => {
        expect(getText(findClaudeStateBadge())).toBe('Inactive');
        expect(findClaudeEnableButton()).toBeNull();
        expect(findClaudeActions()).toBeNull();
      });
    });

    describe('and Claude is enabled for the group', () => {
      setupBeforeEach(async () => {
        localStorage.setItem(
          CLAUDE_INTEGRATION_STORAGE_KEY,
          JSON.stringify({ [GROUP_PATH]: { enabled: true } }),
        );
        await mountClaudeIntegrationsPage({ claudeCanManage: false });
      });

      it('shows Claude as active, without the Enable button', () => {
        expect(getText(findClaudeStateBadge())).toBe('Active');
        expect(findClaudeEnableButton()).toBeNull();
      });

      it('links only to member access from the menu', async () => {
        const toggle = findClaudeActions().querySelector('button');

        toggle.click();

        await waitForAssertion(() => {
          expect(toggle.getAttribute('aria-expanded')).toBe('true');
        });
        expect(findClaudeActionLinks()).toEqual([
          { text: 'Manage member access', href: CLAUDE_USERS_PATH },
        ]);
      });
    });
  });

  describe('when only Claude is available', () => {
    setupBeforeEach(async () => {
      await mountClaudeIntegrationsPage({ complianceApiAvailable: false });
    });

    it('shows only the Claude card', () => {
      expect(findClaudeCard()).not.toBeNull();
      expect(findCard()).toBeNull();
    });
  });
});
