import {
  findToastMessages,
  getText,
  simulatePageReload,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { CLAUDE_MEMBERS_STORAGE_KEY } from 'ee/ai/integrations/graphql/member_access/resolvers';
import { resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_SETUP_FROM_PAGE_PATH,
  GROUP_PATH,
  confirmRemoval,
  findInMemberRow,
  findMemberAccessOff,
  findMemberRow,
  findMemberRows,
  findMembersBulkBar,
  findSelectedTab,
  findTabLinks,
  mountClaudeMemberAccess,
  mountClaudePage,
} from './test_setup';

const userId = (id) => `gid://gitlab/User/${id}`;

const OLIVIA = { id: userId(1), name: 'Olivia Owner', username: 'olivia', connection: 'CONNECTED' };
const ADA = { id: userId(2), name: 'Ada Lovelace', username: 'ada', connection: 'CONNECTED' };
const BOB = { id: userId(3), name: 'Bob Stone', username: 'bob', connection: 'NOT_CONNECTED' };
const CY = { id: userId(4), name: 'Cy Young', username: 'cy', connection: 'CONNECTED' };

const enableClaude = (groupPath = GROUP_PATH) =>
  localStorage.setItem(
    CLAUDE_INTEGRATION_STORAGE_KEY,
    JSON.stringify({ [groupPath]: { enabled: true } }),
  );

const storeMembers = (groups) =>
  localStorage.setItem(CLAUDE_MEMBERS_STORAGE_KEY, JSON.stringify(groups));

const storedDisabledIds = (groupPath = GROUP_PATH) =>
  JSON.parse(localStorage.getItem(CLAUDE_MEMBERS_STORAGE_KEY))[groupPath].disabledIds;

const rowNames = () =>
  findMemberRows().map((row) => getText(row.querySelector('.gl-avatar-labeled-label')));
const findDisable = (name) => findInMemberRow(name, 'claude-member-disable');
const findEnable = (name) => findInMemberRow(name, 'claude-member-enable');
const selectMember = (name) => findMemberRow(name).querySelector('input[type="checkbox"]').click();

describe('Claude member access', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
    window.gon.current_user_id = 1;
    window.gon.current_user_fullname = OLIVIA.name;
    window.gon.current_username = OLIVIA.username;
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when the page opens on the configuration', () => {
    setupBeforeEach(async () => {
      enableClaude();
      storeMembers({ [GROUP_PATH]: { members: [OLIVIA, ADA, BOB], disabledIds: [BOB.id] } });
      await mountClaudePage();
    });

    it('shows the members only once their tab is opened', async () => {
      expect(findMemberRows()).toHaveLength(0);

      findTabLinks()[1].click();

      await waitForAssertion(() => {
        expect(findMemberRows()).toHaveLength(3);
      });
      expect(findSelectedTab()).toBe('Member access');
      expect(window.location.search).toBe('?tab=connected-users');
    });
  });

  describe('when the page opens on member access', () => {
    setupBeforeEach(async () => {
      enableClaude();
      storeMembers({
        [GROUP_PATH]: { members: [OLIVIA, CY, BOB, ADA], disabledIds: [BOB.id] },
        'other-group': { members: [ADA], disabledIds: [ADA.id] },
      });
      await mountClaudeMemberAccess();
    });

    it('lists the members of this group by name, with their access', () => {
      expect(rowNames()).toEqual(['Ada Lovelace', 'Bob Stone', 'Cy Young', 'Olivia Owner']);
      expect(findInMemberRow(BOB.name, 'claude-member-access-disabled')).not.toBeNull();
      expect(findInMemberRow(ADA.name, 'claude-member-access-disabled')).toBeNull();
      expect(findDisable(ADA.name)).not.toBeNull();
      expect(findEnable(BOB.name)).not.toBeNull();
    });

    it('disables a member after a confirmation, and keeps it across a reload', async () => {
      findDisable(ADA.name).click();
      await confirmRemoval();

      await waitForElement(() => findEnable(ADA.name));
      expect(getText(findMemberRow(ADA.name))).toContain('Access disabled');
      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Claude access disabled for Ada Lovelace');
      });
      await waitForAssertion(() => {
        expect(document.activeElement).toBe(findEnable(ADA.name));
      });
      expect(storedDisabledIds()).toEqual([BOB.id, ADA.id]);
      expect(storedDisabledIds('other-group')).toEqual([ADA.id]);

      await simulatePageReload(mountClaudeMemberAccess);

      expect(findEnable(ADA.name)).not.toBeNull();
    });

    it('enables a member at once', async () => {
      findEnable(BOB.name).click();

      await waitForElement(() => findDisable(BOB.name));
      expect(getText(findMemberRow(BOB.name))).not.toContain('Access disabled');
      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Claude access enabled for Bob Stone');
      });
      expect(storedDisabledIds()).toEqual([]);
      expect(storedDisabledIds('other-group')).toEqual([ADA.id]);
    });

    it('shows the change after the tab was left while it was being made', async () => {
      findEnable(BOB.name).click();
      findTabLinks()[0].click();
      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Claude access enabled for Bob Stone');
      });

      findTabLinks()[1].click();

      await waitForElement(() => findDisable(BOB.name));
    });

    it('disables the selected members together', async () => {
      selectMember(ADA.name);
      await waitForElement(findMembersBulkBar);
      selectMember(CY.name);
      await waitForAssertion(() => {
        expect(getText(findMembersBulkBar())).toContain('2 members selected');
      });
      await waitAndClick(
        () =>
          findMembersBulkBar()?.querySelector('[data-testid="claude-members-bulk-disable"]') ??
          null,
      );
      await confirmRemoval();

      await waitForElement(() => findEnable(CY.name));
      expect(findEnable(ADA.name)).not.toBeNull();
      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Claude access disabled for 2 members');
      });
      expect(findMembersBulkBar()).toBeNull();
    });

    it('moves to the rows after a bulk action that leaves members selected', async () => {
      selectMember(BOB.name);
      await waitForElement(findMembersBulkBar);
      selectMember(ADA.name);
      await waitForAssertion(() => {
        expect(getText(findMembersBulkBar())).toContain('2 members selected');
      });
      selectMember(CY.name);
      await waitForAssertion(() => {
        expect(getText(findMembersBulkBar())).toContain('3 members selected');
      });
      await waitAndClick(
        () =>
          findMembersBulkBar()?.querySelector('[data-testid="claude-members-bulk-disable"]') ??
          null,
      );
      await confirmRemoval();

      await waitForElement(() => findEnable(ADA.name));
      await waitForAssertion(() => {
        expect(document.activeElement.tagName).toBe('TABLE');
      });
      expect(getText(findMembersBulkBar())).toContain('1 member selected');
    });
  });

  describe('when the address carries a search and a filter', () => {
    setupBeforeEach(async () => {
      enableClaude();
      storeMembers({ [GROUP_PATH]: { members: [OLIVIA, CY, BOB, ADA], disabledIds: [BOB.id] } });
      await mountClaudeMemberAccess({ search: '&search=o&access=disabled' });
    });

    it('opens the member access tab on the matching members', () => {
      expect(findSelectedTab()).toBe('Member access');
      expect(rowNames()).toEqual(['Bob Stone']);
    });
  });

  describe('when the list is filtered to members with access', () => {
    setupBeforeEach(async () => {
      enableClaude();
      storeMembers({ [GROUP_PATH]: { members: [OLIVIA, CY, BOB, ADA], disabledIds: [BOB.id] } });
      await mountClaudeMemberAccess({ search: '&access=enabled' });
    });

    it('moves to the rows once a disabled member has left the list', async () => {
      findDisable(ADA.name).click();
      await confirmRemoval();

      await waitForAssertion(() => {
        expect(rowNames()).toEqual(['Cy Young', 'Olivia Owner']);
      });
      await waitForAssertion(() => {
        expect(document.activeElement.tagName).toBe('TABLE');
      });
    });
  });

  describe('when no members are stored for the group', () => {
    setupBeforeEach(async () => {
      enableClaude();
      await mountClaudeMemberAccess();
    });

    it('lists the current user, who cannot change their own access', () => {
      expect(rowNames()).toEqual(['Olivia Owner']);
      expect(findInMemberRow(OLIVIA.name, 'claude-member-self')).not.toBeNull();
      expect(
        findInMemberRow(OLIVIA.name, 'claude-member-self-action').getAttribute('aria-disabled'),
      ).toBe('true');
    });
  });

  describe('when the user cannot manage Claude', () => {
    setupBeforeEach(async () => {
      enableClaude();
      storeMembers({ [GROUP_PATH]: { members: [OLIVIA, ADA, BOB], disabledIds: [BOB.id] } });
      await mountClaudeMemberAccess({ canManage: false });
    });

    it('lists the members with nothing to select or change', () => {
      expect(findMemberRows()).toHaveLength(3);
      expect(getText(findMemberRow(BOB.name))).toContain('Access disabled');
      expect(document.querySelector('input[type="checkbox"]')).toBeNull();
      expect(findDisable(ADA.name)).toBeNull();
      expect(findEnable(BOB.name)).toBeNull();
    });
  });

  describe('when Claude is not enabled', () => {
    setupBeforeEach(async () => {
      storeMembers({ [GROUP_PATH]: { members: [OLIVIA, ADA], disabledIds: [] } });
      await mountClaudePage({ search: '?tab=connected-users' });
      await waitForElement(findMemberAccessOff);
    });

    it('says so in place of the members, with the way to enable it', () => {
      expect(getText(findMemberAccessOff())).toContain('Integration is disabled');
      expect(findMemberAccessOff().querySelector('a').getAttribute('href')).toBe(
        CLAUDE_SETUP_FROM_PAGE_PATH,
      );
      expect(findMemberRows()).toHaveLength(0);
    });
  });

  describe('when Claude is not enabled and the user cannot manage it', () => {
    setupBeforeEach(async () => {
      await mountClaudePage({ search: '?tab=connected-users', canManage: false });
      await waitForElement(findMemberAccessOff);
    });

    it('says so without a way to enable it', () => {
      expect(findMemberAccessOff().querySelector('a')).toBeNull();
    });
  });
});
