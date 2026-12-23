import { nextTick } from 'vue';
import {
  GlDisclosureDropdown,
  GlDisclosureDropdownGroup,
  GlDisclosureDropdownItem,
  GlLink,
} from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import InviteMembersTrigger from '~/invite_members/components/invite_members_trigger.vue';
import CreateWorkItemModal from '~/work_items/components/create_work_item_modal.vue';
import CreateMenu from '~/super_sidebar/components/create_menu.vue';
import { CREATION_CONTEXT_SUPER_SIDEBAR } from '~/work_items/constants';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { createNewMenuGroups, createNewMenuProjects } from '../mock_data';

describe('CreateMenu component', () => {
  let wrapper;

  const findGlDisclosureDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findGlDisclosureDropdownGroups = () => wrapper.findAllComponents(GlDisclosureDropdownGroup);
  const findGlDisclosureDropdownItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);
  const findInviteMembersTrigger = () => wrapper.findComponent(InviteMembersTrigger);
  const findCreateWorkItemModalTrigger = () =>
    wrapper.findComponentByTestId('new-work-item-trigger');
  const findCreateWorkItemModal = () => wrapper.findComponentByTestId('new-work-item-modal');

  const clickCreateWorkItemTrigger = async (eventInit = {}) => {
    const event = new MouseEvent('click', { bubbles: true, cancelable: true, ...eventInit });
    findCreateWorkItemModalTrigger().element.dispatchEvent(event);
    await nextTick();
    return event;
  };

  const createWrapper = ({ props = {}, provide = {}, stubs = {} } = {}) => {
    wrapper = shallowMountExtended(CreateMenu, {
      provide: {
        isImpersonating: false,
        fullPath: 'full-path',
        isGroup: false,
        ...provide,
      },
      propsData: {
        groups: createNewMenuGroups,
        ...props,
      },
      stubs: {
        InviteMembersTrigger,
        CreateWorkItemModal,
        GlDisclosureDropdown,
        ...stubs,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
  };

  describe('default', () => {
    beforeEach(() => {
      createWrapper();
    });

    it("sets the toggle's label", () => {
      expect(findGlDisclosureDropdown().props('toggleText')).toBe('Create new…');
    });
    it('has correct amount of dropdown groups', () => {
      const items = findGlDisclosureDropdownGroups();

      expect(items.exists()).toBe(true);
      expect(items).toHaveLength(createNewMenuGroups.length);
    });

    it('has correct amount of dropdown items', () => {
      const items = findGlDisclosureDropdownItems();
      const numberOfMenuItems = createNewMenuGroups
        .map((group) => group.items.length)
        .reduce((a, b) => a + b);

      expect(items.exists()).toBe(true);
      expect(items).toHaveLength(numberOfMenuItems);
    });

    it('renders the invite member trigger', () => {
      expect(findInviteMembersTrigger().exists()).toBe(true);
    });

    describe('create new work item modal', () => {
      it('renders work item menu item correctly', () => {
        createWrapper({ props: { groups: createNewMenuProjects } });

        expect(findCreateWorkItemModalTrigger().exists()).toBe(true);
      });

      it('does not render the modal by default', () => {
        createWrapper({ props: { groups: createNewMenuProjects } });

        expect(findCreateWorkItemModal().exists()).toBe(false);
      });

      describe('when clicking work item dropdown item', () => {
        beforeEach(async () => {
          createWrapper({ props: { groups: createNewMenuProjects } });
          await clickCreateWorkItemTrigger();
          await nextTick();
        });

        it('shows modal', () => {
          expect(findCreateWorkItemModal().props()).toMatchObject({
            creationContext: CREATION_CONTEXT_SUPER_SIDEBAR,
            hideButton: true,
            isGroup: false,
            visible: true,
          });
        });
      });

      describe('when the modal is open', () => {
        beforeEach(async () => {
          createWrapper({ props: { groups: createNewMenuProjects } });
          await clickCreateWorkItemTrigger();
          await nextTick();
        });

        it('hides modal', async () => {
          expect(findCreateWorkItemModal().props('visible')).toBe(true);

          findCreateWorkItemModal().vm.$emit('hide-modal');
          await nextTick();

          expect(findCreateWorkItemModal().props('visible')).toBe(false);
        });
      });

      describe('when the modal has not been opened yet', () => {
        beforeEach(() => {
          createWrapper({ props: { groups: createNewMenuProjects } });
        });

        it('lazy loads CreateWorkItemModal but does not unmount it', async () => {
          expect(findCreateWorkItemModal().exists()).toBe(false);

          await clickCreateWorkItemTrigger();
          await nextTick();

          expect(findCreateWorkItemModal().exists()).toBe(true);

          findCreateWorkItemModal().vm.$emit('hide-modal');
          await nextTick();

          expect(findCreateWorkItemModal().exists()).toBe(true);
        });
      });

      describe('link', () => {
        beforeEach(() => {
          createWrapper({
            props: { groups: createNewMenuProjects },
            stubs: { GlDisclosureDropdownItem },
          });
        });

        it('renders a link with the work item href', () => {
          expect(findCreateWorkItemModalTrigger().findComponent(GlLink).attributes('href')).toBe(
            'issues/new',
          );
        });

        it('prevents navigation and shows the modal on a plain click', async () => {
          const event = await clickCreateWorkItemTrigger();

          expect(event.defaultPrevented).toBe(true);
          expect(findCreateWorkItemModal().props('visible')).toBe(true);
        });

        it('shows the modal on keyboard Enter', async () => {
          findCreateWorkItemModalTrigger().trigger('keydown', { code: 'Enter' });
          await nextTick();

          expect(findCreateWorkItemModal().props('visible')).toBe(true);
        });

        it.each([{ metaKey: true }, { ctrlKey: true }, { shiftKey: true }])(
          'does not prevent navigation or show the modal on click with %o',
          async (eventInit) => {
            const event = await clickCreateWorkItemTrigger(eventInit);

            expect(event.defaultPrevented).toBe(false);
            expect(findCreateWorkItemModal().exists()).toBe(false);
          },
        );

        it('removes the click listener on unmount', () => {
          const removeEventListenerSpy = jest.spyOn(wrapper.element, 'removeEventListener');

          wrapper.destroy();

          expect(removeEventListenerSpy).toHaveBeenCalledWith('click', expect.any(Function));
        });
      });

      describe('preselected work item type', () => {
        describe('when in a group', () => {
          beforeEach(async () => {
            createWrapper({ provide: { isGroup: true } });
            await clickCreateWorkItemTrigger();
            await nextTick();
          });

          it('does not preselect a work item type', () => {
            expect(findCreateWorkItemModal().props('preselectedWorkItemType')).toBe(null);
          });
        });

        describe('when not in a group', () => {
          beforeEach(async () => {
            createWrapper({ provide: { isGroup: false } });
            await clickCreateWorkItemTrigger();
            await nextTick();
          });

          it('does not preselect a work item type', () => {
            expect(findCreateWorkItemModal().props('preselectedWorkItemType')).toBe(null);
          });
        });
      });
    });

    describe('when the dropdown is opened', () => {
      let tooltip;
      beforeEach(async () => {
        findGlDisclosureDropdown().vm.$emit('shown');
        await nextTick();
        tooltip = getBinding(findGlDisclosureDropdown().element, 'gl-tooltip');
      });

      it('hides the tooltip', () => {
        expect(tooltip.value).toBe('');
      });
    });

    describe('when the dropdown is closed', () => {
      let tooltip;
      beforeEach(async () => {
        findGlDisclosureDropdown().vm.$emit('shown');
        findGlDisclosureDropdown().vm.$emit('hidden');
        await nextTick();
        tooltip = getBinding(findGlDisclosureDropdown().element, 'gl-tooltip');
      });

      it('shows the tooltip', () => {
        expect(tooltip.value).toBe('Create new…');
      });
    });
  });
});
