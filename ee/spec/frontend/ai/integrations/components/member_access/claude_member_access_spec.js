import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlEmptyState, GlFormCheckbox } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import setWindowLocation from 'helpers/set_window_location_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import showGlobalToast from '~/vue_shared/plugins/global_toast';
import ClaudeMemberAccess from 'ee/ai/integrations/components/member_access/claude_member_access.vue';
import ClaudeMemberDisableModal from 'ee/ai/integrations/components/member_access/claude_member_disable_modal.vue';
import ClaudeMembersList from 'ee/ai/integrations/components/member_access/claude_members_list.vue';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/vue_shared/plugins/global_toast');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const SETUP_PATH = '/groups/my-group/-/automate/integrations/claude/setup?from=claude';
const CURRENT_USER_ID = 1;

const member = (id, { name = `Member ${id}`, access = 'ENABLED' } = {}) => ({
  __typename: 'AiConnectorUser',
  access,
  connection: 'CONNECTED',
  user: {
    __typename: 'UserCore',
    id: `gid://gitlab/User/${id}`,
    name,
    username: `member${id}`,
    avatarUrl: `/avatar${id}.png`,
    webPath: `/member${id}`,
  },
});

const SELF = member(CURRENT_USER_ID, { name: 'Olivia Owner' });
const ADA = member(2, { name: "Ada O'Neil & <Co>" });
const BOB = member(3, { name: 'Bob', access: 'DISABLED' });
const CY = member(4, { name: 'Cy', access: 'DISABLED' });

const withAccess = (target, access) => ({ ...target, access });
const usersPayload = (...members) => members.map(({ user }) => ({ id: user.id }));

describe('ClaudeMemberAccess', () => {
  let wrapper;
  let nodes;
  let membersResolver;
  let enableResolver;
  let holdRefresh;

  const page = () => ({
    __typename: 'AiConnectorUserConnection',
    nodes,
    pageInfo: {
      __typename: 'PageInfo',
      hasNextPage: false,
      hasPreviousPage: false,
      startCursor: null,
      endCursor: null,
    },
  });

  const enablePayload = (users, errors = []) => ({
    __typename: 'ClaudeMembersEnablePayload',
    users: users && users.map((user) => ({ __typename: 'UserCore', ...user })),
    errors,
  });

  const createComponent = ({ props = {} } = {}) => {
    const { apolloProvider } = createControlledMockApollo([], {
      Query: { claudeMembers: membersResolver },
      Mutation: { claudeMembersEnable: enableResolver },
    });

    wrapper = mountExtended(ClaudeMemberAccess, {
      apolloProvider,
      propsData: {
        groupFullPath: GROUP_PATH,
        enabled: true,
        canManage: true,
        setupPath: SETUP_PATH,
        ...props,
      },
      stubs: {
        ClaudeMemberDisableModal: stubComponent(ClaudeMemberDisableModal, {
          template: '<div></div>',
        }),
      },
      attachTo: document.body,
    });
  };

  const findList = () => wrapper.findComponent(ClaudeMembersList);
  const findModal = () => wrapper.findComponent(ClaudeMemberDisableModal);
  const findOffState = () => wrapper.findComponent(GlEmptyState);
  const findRows = () => wrapper.findAllByTestId('claude-member-row');
  const findRowByName = (name) => findRows().wrappers.find((row) => row.text().includes(name));
  const findEnableButton = (name) =>
    findRowByName(name).find('[data-testid="claude-member-enable"]');
  const findDisableButton = (name) =>
    findRowByName(name).find('[data-testid="claude-member-disable"]');
  const findBulkBar = () => wrapper.findByTestId('claude-members-bulk-bar');
  const findSelectedCount = () => wrapper.findByTestId('claude-members-selected-count');
  const findBulkEnable = () => wrapper.findByTestId('claude-members-bulk-enable');
  const findBulkDisable = () => wrapper.findByTestId('claude-members-bulk-disable');
  const findSearchInput = () => findList().find('input');
  const findTable = () => findList().find('table');
  const isBlocked = (button) => button.attributes('aria-disabled') === 'true';

  const select = async (...names) => {
    for (const name of names) {
      findRowByName(name).findComponent(GlFormCheckbox).vm.$emit('change', true);
      // eslint-disable-next-line no-await-in-loop
      await waitForPromises();
    }
  };

  const holdNextRefresh = () => {
    membersResolver.mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          holdRefresh = () => resolve(page());
        }),
    );
  };

  beforeEach(() => {
    window.gon = { current_user_id: CURRENT_USER_ID };
    setWindowLocation('?tab=connected-users');
    nodes = [SELF, ADA, BOB, CY];
    membersResolver = jest.fn().mockImplementation(() => Promise.resolve(page()));
    enableResolver = jest.fn().mockResolvedValue(enablePayload(usersPayload(BOB)));
  });

  describe('when Claude is not enabled', () => {
    describe('and the user can manage it', () => {
      beforeEach(async () => {
        createComponent({ props: { enabled: false } });
        await waitForPromises();
      });

      it('says so, and offers the way to enable it', () => {
        expect(findOffState().props()).toMatchObject({
          title: 'Integration is disabled',
          description:
            'Enable the integration to let your team use Claude with your GitLab projects, with access and tool permissions you control.',
          primaryButtonText: 'Enable integration',
          primaryButtonLink: SETUP_PATH,
        });
      });

      it('shows no members and does not ask for them', () => {
        expect(findList().exists()).toBe(false);
        expect(findModal().exists()).toBe(false);
        expect(membersResolver).not.toHaveBeenCalled();
      });
    });

    describe('and the user cannot manage it', () => {
      beforeEach(async () => {
        createComponent({ props: { enabled: false, canManage: false } });
        await waitForPromises();
      });

      it('says so, without a way to enable it', () => {
        expect(findOffState().props('title')).toBe('Integration is disabled');
        expect(findOffState().props('description')).toBeNull();
        expect(findOffState().props('primaryButtonText')).toBeNull();
        expect(wrapper.find('a').exists()).toBe(false);
      });
    });
  });

  describe('when the user cannot manage access', () => {
    beforeEach(async () => {
      createComponent({ props: { canManage: false } });
      await waitForPromises();
    });

    it('shows the members read-only, with nothing to confirm', () => {
      expect(findRows()).toHaveLength(4);
      expect(findList().props('canManage')).toBe(false);
      expect(findModal().exists()).toBe(false);
    });
  });

  describe('when Claude is enabled and the user can manage access', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('lists the members of the group, with no off state', () => {
      expect(findList().props()).toMatchObject({
        groupFullPath: GROUP_PATH,
        canManage: true,
        busy: false,
        selected: [],
      });
      expect(findOffState().exists()).toBe(false);
    });

    it('keeps the modal closed and without members', () => {
      expect(findModal().props()).toMatchObject({
        groupFullPath: GROUP_PATH,
        members: [],
        visible: false,
      });
    });

    it('hands the selection back to the list', async () => {
      await select(ADA.user.name, BOB.user.name);

      expect(findSelectedCount().text()).toBe('2 members selected');
    });

    describe('disabling one member', () => {
      beforeEach(async () => {
        await select(ADA.user.name, BOB.user.name);
        await findDisableButton(ADA.user.name).trigger('click');
      });

      it('asks first, in the modal, for that member', () => {
        expect(findModal().props('visible')).toBe(true);
        expect(findModal().props('members')).toEqual([expect.objectContaining(ADA)]);
      });

      describe('and closing the modal without confirming', () => {
        beforeEach(async () => {
          findDisableButton(ADA.user.name).element.focus();
          findModal().vm.$emit('change', false);
          findModal().vm.$emit('hidden');
          await waitForPromises();
        });

        it('closes it, keeps the selection, and changes nothing', () => {
          expect(findModal().props()).toMatchObject({ visible: false, members: [] });
          expect(findSelectedCount().text()).toBe('2 members selected');
          expect(membersResolver).toHaveBeenCalledTimes(1);
          expect(showGlobalToast).not.toHaveBeenCalled();
        });

        it('leaves the focus to the modal, which returns it to its opener', () => {
          expect(document.activeElement).toBe(findDisableButton(ADA.user.name).element);
        });
      });

      describe('once the member is disabled', () => {
        beforeEach(async () => {
          nodes = [SELF, withAccess(ADA, 'DISABLED'), BOB, CY];
          holdNextRefresh();
          findModal().vm.$emit('disabled', usersPayload(ADA));
          await waitForPromises();
        });

        it('keeps the modal open while the list is refreshed', () => {
          expect(membersResolver).toHaveBeenCalledTimes(2);
          expect(findModal().props('visible')).toBe(true);
          expect(showGlobalToast).not.toHaveBeenCalled();
        });

        describe('and the list shows the change', () => {
          beforeEach(async () => {
            holdRefresh();
            await waitForPromises();
          });

          it('closes the modal over a row that now offers to enable access', () => {
            expect(findModal().props('visible')).toBe(false);
            expect(findEnableButton(ADA.user.name).exists()).toBe(true);
          });

          it('confirms it by name, written as typed', () => {
            expect(showGlobalToast).toHaveBeenCalledTimes(1);
            expect(showGlobalToast).toHaveBeenCalledWith(
              "Claude access disabled for Ada O'Neil & <Co>",
            );
          });

          it('takes the member out of the selection and keeps the other one', () => {
            expect(findSelectedCount().text()).toBe('1 member selected');
            expect(findList().props('selected')).toEqual([expect.objectContaining(BOB)]);
          });

          it('moves the focus to the action of that row once the modal is hidden', async () => {
            findModal().vm.$emit('hidden');
            await waitForPromises();

            expect(document.activeElement).toBe(findEnableButton(ADA.user.name).element);
          });
        });
      });

      describe('once the member is disabled and the list no longer shows them', () => {
        beforeEach(async () => {
          nodes = [SELF, BOB, CY];
          findModal().vm.$emit('disabled', usersPayload(ADA));
          await waitForPromises();
          findModal().vm.$emit('hidden');
          await waitForPromises();
        });

        it('moves the focus to the rows', () => {
          expect(document.activeElement).toBe(findTable().element);
        });
      });

      describe('once the member is disabled and the list shows nobody', () => {
        beforeEach(async () => {
          nodes = [];
          findModal().vm.$emit('disabled', usersPayload(ADA));
          await waitForPromises();
          findModal().vm.$emit('hidden');
          await waitForPromises();
        });

        it('moves the focus to the search', () => {
          expect(document.activeElement).toBe(findSearchInput().element);
        });
      });

      describe('when another Owner had already disabled the member', () => {
        beforeEach(async () => {
          nodes = [SELF, withAccess(ADA, 'DISABLED'), BOB, CY];
          findModal().vm.$emit('disabled', []);
          await waitForPromises();
        });

        it('says so, shows the member as disabled, and drops them from the selection', () => {
          expect(showGlobalToast).toHaveBeenCalledWith('Access was already disabled.');
          expect(findEnableButton(ADA.user.name).exists()).toBe(true);
          expect(findList().props('selected')).toEqual([expect.objectContaining(BOB)]);
        });
      });

      describe('when the list cannot be refreshed afterwards', () => {
        beforeEach(async () => {
          membersResolver.mockRejectedValueOnce(new Error('boom'));
          findModal().vm.$emit('disabled', usersPayload(ADA));
          await waitForPromises();
        });

        it('still closes the modal and confirms the change', () => {
          expect(findModal().props('visible')).toBe(false);
          expect(showGlobalToast).toHaveBeenCalledWith(
            "Claude access disabled for Ada O'Neil & <Co>",
          );
        });

        it('leaves the error to the list', () => {
          expect(wrapper.findByTestId('claude-members-error').exists()).toBe(true);
          expect(wrapper.findByTestId('claude-member-access-enable-error').exists()).toBe(false);
        });
      });
    });

    describe('disabling several members', () => {
      beforeEach(async () => {
        nodes = [SELF, ADA, member(5), BOB];
        wrapper.destroy();
        createComponent();
        await waitForPromises();
        await select(ADA.user.name, 'Member 5', BOB.user.name);
        await findBulkDisable().trigger('click');
      });

      it('asks only for the members whose access is enabled', () => {
        expect(findModal().props('members')).toEqual([
          expect.objectContaining(ADA),
          expect.objectContaining(member(5)),
        ]);
      });

      describe('once one of them is disabled, the other having been disabled already', () => {
        beforeEach(async () => {
          nodes = [SELF, withAccess(ADA, 'DISABLED'), withAccess(member(5), 'DISABLED'), BOB];
          findModal().vm.$emit('disabled', usersPayload(ADA));
          await waitForPromises();
          findModal().vm.$emit('hidden');
          await waitForPromises();
        });

        it('counts the members that changed', () => {
          expect(showGlobalToast).toHaveBeenCalledWith('Claude access disabled for 1 member');
        });

        it('takes every member that was sent out of the selection', () => {
          expect(findList().props('selected')).toEqual([expect.objectContaining(BOB)]);
        });

        it('moves the focus to the rows', () => {
          expect(document.activeElement).toBe(findTable().element);
        });
      });

      describe('once both are disabled', () => {
        beforeEach(async () => {
          findModal().vm.$emit('disabled', usersPayload(ADA, member(5)));
          await waitForPromises();
        });

        it('confirms it with the count', () => {
          expect(showGlobalToast).toHaveBeenCalledWith('Claude access disabled for 2 members');
        });
      });
    });

    describe('enabling one member', () => {
      beforeEach(async () => {
        await select(ADA.user.name, BOB.user.name);
        nodes = [SELF, ADA, withAccess(BOB, 'ENABLED'), CY];
        holdNextRefresh();
        await findEnableButton(BOB.user.name).trigger('click');
        await waitForPromises();
      });

      it('enables at once, without the modal', () => {
        expect(enableResolver).toHaveBeenCalledTimes(1);
        expect(enableResolver.mock.calls[0][1]).toEqual({
          groupPath: GROUP_PATH,
          userIds: [BOB.user.id],
        });
        expect(findModal().props('visible')).toBe(false);
      });

      it('blocks every action until the list shows the change', () => {
        expect(findList().props('busy')).toBe(true);
        expect(isBlocked(findDisableButton(ADA.user.name))).toBe(true);
        expect(isBlocked(findEnableButton(CY.user.name))).toBe(true);
        expect(isBlocked(findBulkEnable())).toBe(true);
        expect(showGlobalToast).not.toHaveBeenCalled();
      });

      it('ignores a second request and a request to disable meanwhile', async () => {
        findList().vm.$emit('enable', [CY]);
        findList().vm.$emit('disable', [ADA]);
        await waitForPromises();

        expect(enableResolver).toHaveBeenCalledTimes(1);
        expect(findModal().props('visible')).toBe(false);
      });

      describe('and the list shows the change', () => {
        beforeEach(async () => {
          holdRefresh();
          await waitForPromises();
        });

        it('offers to disable that member again, and frees the actions', () => {
          expect(findDisableButton(BOB.user.name).exists()).toBe(true);
          expect(findList().props('busy')).toBe(false);
          expect(isBlocked(findEnableButton(CY.user.name))).toBe(false);
        });

        it('confirms it by name', () => {
          expect(showGlobalToast).toHaveBeenCalledTimes(1);
          expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for Bob');
        });

        it('takes the member out of the selection and keeps the other one', () => {
          expect(findList().props('selected')).toEqual([expect.objectContaining(ADA)]);
        });

        it('moves the focus to the action of that row', () => {
          expect(document.activeElement).toBe(findDisableButton(BOB.user.name).element);
        });
      });

      describe('and the search took the focus before the list shows the change', () => {
        beforeEach(async () => {
          findSearchInput().element.focus();
          holdRefresh();
          await waitForPromises();
        });

        it('leaves the focus in the search', () => {
          expect(findDisableButton(BOB.user.name).exists()).toBe(true);
          expect(document.activeElement).toBe(findSearchInput().element);
        });
      });
    });

    describe('when the tab is left while a member is being enabled', () => {
      let finishEnabling;

      beforeEach(async () => {
        jest.spyOn(console, 'warn').mockImplementation(() => {});
        enableResolver.mockImplementation(
          () =>
            new Promise((resolve) => {
              finishEnabling = () => resolve(enablePayload(usersPayload(BOB)));
            }),
        );
        await findEnableButton(BOB.user.name).trigger('click');
        wrapper.destroy();
        finishEnabling();
        await waitForPromises();
      });

      it('confirms the change without asking for a list that is gone', () => {
        expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for Bob');
        // eslint-disable-next-line no-console
        expect(console.warn).not.toHaveBeenCalled();
      });
    });

    describe('when the tab is left while enabling fails', () => {
      let failEnabling;

      beforeEach(async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        enableResolver.mockImplementation(
          () =>
            new Promise((resolve) => {
              failEnabling = () => resolve(enablePayload(null, ['too_many']));
            }),
        );
        await findEnableButton(BOB.user.name).trigger('click');
        wrapper.destroy();
        failEnabling();
        await waitForPromises();
      });

      it('does not look for a message that is gone', () => {
        // eslint-disable-next-line no-console
        expect(console.error).not.toHaveBeenCalled();
      });
    });

    describe('enabling several members', () => {
      beforeEach(async () => {
        enableResolver.mockResolvedValue(enablePayload(usersPayload(BOB)));
        await select(ADA.user.name, BOB.user.name, CY.user.name);
        nodes = [SELF, ADA, withAccess(BOB, 'ENABLED'), withAccess(CY, 'ENABLED')];
        await findBulkEnable().trigger('click');
        await waitForPromises();
      });

      it('sends only the members whose access is disabled', () => {
        expect(enableResolver.mock.calls[0][1].userIds).toEqual([BOB.user.id, CY.user.id]);
      });

      it('counts the members that changed', () => {
        expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for 1 member');
      });

      it('takes every member that was sent out of the selection', () => {
        expect(findList().props('selected')).toEqual([expect.objectContaining(ADA)]);
      });

      it('moves the focus to the rows', () => {
        expect(document.activeElement).toBe(findTable().element);
      });
    });

    describe('when the selection is used up by the action', () => {
      beforeEach(async () => {
        enableResolver.mockResolvedValue(enablePayload(usersPayload(BOB, CY)));
        await select(BOB.user.name, CY.user.name);
        nodes = [SELF, ADA, withAccess(BOB, 'ENABLED'), withAccess(CY, 'ENABLED')];
        await findBulkEnable().trigger('click');
        await waitForPromises();
      });

      it('removes the bulk actions, confirms with the count, and moves the focus to the rows', () => {
        expect(findBulkBar().exists()).toBe(false);
        expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for 2 members');
        expect(document.activeElement).toBe(findTable().element);
      });
    });

    describe('when another Owner had already enabled the member', () => {
      beforeEach(async () => {
        enableResolver.mockResolvedValue(enablePayload([]));
        nodes = [SELF, ADA, withAccess(BOB, 'ENABLED'), CY];
        await findEnableButton(BOB.user.name).trigger('click');
        await waitForPromises();
      });

      it('says so and shows the member as enabled', () => {
        expect(showGlobalToast).toHaveBeenCalledWith('Access was already enabled.');
        expect(findDisableButton(BOB.user.name).exists()).toBe(true);
      });
    });

    describe('when the list cannot be refreshed after enabling', () => {
      beforeEach(async () => {
        membersResolver.mockRejectedValueOnce(new Error('boom'));
        await findEnableButton(BOB.user.name).trigger('click');
        await waitForPromises();
      });

      it('confirms the change, frees the actions, and leaves the error to the list', () => {
        expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for Bob');
        expect(findList().props('busy')).toBe(false);
        expect(wrapper.findByTestId('claude-members-error').exists()).toBe(true);
        expect(wrapper.findByTestId('claude-member-access-enable-error').exists()).toBe(false);
      });

      it('moves the focus to that error, not into the search', () => {
        expect(document.activeElement).toBe(wrapper.findByTestId('claude-members-error').element);
      });
    });

    describe('when enabling fails after the search took the focus', () => {
      beforeEach(async () => {
        let fail;
        enableResolver.mockImplementation(
          () =>
            new Promise((resolve, reject) => {
              fail = () => reject(new Error('boom'));
            }),
        );
        await findEnableButton(BOB.user.name).trigger('click');
        await waitForPromises();
        findSearchInput().element.focus();
        fail();
        await waitForPromises();
      });

      it('shows the message and leaves the focus in the search', () => {
        expect(wrapper.findByTestId('claude-member-access-enable-error').exists()).toBe(true);
        expect(document.activeElement).toBe(findSearchInput().element);
      });
    });

    describe.each([
      ['the request fails', () => enableResolver.mockRejectedValue(new Error('boom')), 1],
      [
        'the API refuses',
        () => enableResolver.mockResolvedValue(enablePayload(null, ['too_many'])),
        0,
      ],
      [
        'the API reports errors next to users',
        () => enableResolver.mockResolvedValue(enablePayload(usersPayload(BOB), ['partial'])),
        0,
      ],
      [
        'the API answers without users',
        () => enableResolver.mockResolvedValue(enablePayload(null)),
        0,
      ],
    ])('when enabling fails because %s', (_, arrange, reports) => {
      const findError = () => wrapper.findByTestId('claude-member-access-enable-error');

      beforeEach(async () => {
        arrange();
        await select(BOB.user.name);
        findEnableButton(BOB.user.name).element.focus();
        await findEnableButton(BOB.user.name).trigger('click');
        await waitForPromises();
      });

      it('says so with our own text', () => {
        expect(findError().text()).toBe('Could not enable access. Try again.');
        expect(wrapper.text()).not.toContain('boom');
        expect(wrapper.text()).not.toContain('too_many');
      });

      it('moves the focus to the message, which sits above the list', () => {
        expect(document.activeElement).toBe(findError().element);
      });

      it(`reports ${reports ? 'the error once' : 'nothing, because nothing was thrown'}`, () => {
        expect(Sentry.captureException).toHaveBeenCalledTimes(reports);
      });

      it('changes nothing: no refresh, no confirmation, same selection, actions free', () => {
        expect(membersResolver).toHaveBeenCalledTimes(1);
        expect(showGlobalToast).not.toHaveBeenCalled();
        expect(findSelectedCount().text()).toBe('1 member selected');
        expect(findList().props('busy')).toBe(false);
        expect(isBlocked(findEnableButton(BOB.user.name))).toBe(false);
      });

      it('lets the user dismiss the message', async () => {
        findError().findComponent(GlAlert).vm.$emit('dismiss');
        await waitForPromises();

        expect(findError().exists()).toBe(false);
        expect(document.activeElement).toBe(findTable().element);
      });

      describe('and enabling is tried again', () => {
        beforeEach(async () => {
          enableResolver.mockResolvedValue(enablePayload(usersPayload(BOB)));
          await findEnableButton(BOB.user.name).trigger('click');
          await waitForPromises();
        });

        it('removes the message and confirms the change', () => {
          expect(findError().exists()).toBe(false);
          expect(showGlobalToast).toHaveBeenCalledWith('Claude access enabled for Bob');
        });
      });

      describe('and a disable is started', () => {
        beforeEach(async () => {
          await findDisableButton(ADA.user.name).trigger('click');
        });

        it('removes the message and opens the modal', () => {
          expect(findError().exists()).toBe(false);
          expect(findModal().props('visible')).toBe(true);
        });
      });
    });
  });
});
