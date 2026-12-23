import { GlButton, GlPopover } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createAlert } from '~/alert';
import { visitUrl } from '~/lib/utils/url_utility';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import EntryApp from 'ee/dependency_firewall/entry/components/entry_app.vue';
import CommonQuestions from 'ee/dependency_firewall/entry/components/common_questions.vue';
import EnableWithCreditsModal from 'ee/dependency_firewall/entry/components/enable_with_credits_modal.vue';
import enableMutation from 'ee/dependency_firewall/entry/graphql/mutations/dependency_firewall_enable.mutation.graphql';
import entryQuery from 'ee/dependency_firewall/entry/graphql/queries/dependency_firewall_entry.query.graphql';

jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');
// jsdom cannot navigate, so the visit to Settings > Secure is recorded instead.
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

Vue.use(VueApollo);

const permissionResponse = (enableDependencyFirewall) => ({
  data: {
    group: {
      __typename: 'Group',
      id: 'gid://gitlab/Group/1',
      userPermissions: { __typename: 'GroupPermissions', enableDependencyFirewall },
    },
  },
});

const enableResponse = (errors = []) => ({
  data: { dependencyFirewallEnable: { __typename: 'DependencyFirewallEnablePayload', errors } },
});

describe('DependencyFirewallEntryApp', () => {
  let wrapper;
  let apollo;
  let permissionHandler;
  let enableHandler;
  let dismissAlert;

  const createComponent = () => {
    dismissAlert = jest.fn();
    createAlert.mockReturnValue({ dismiss: dismissAlert });
    permissionHandler = jest.fn().mockResolvedValue(permissionResponse(true));
    enableHandler = jest.fn().mockResolvedValue(enableResponse());
    apollo = createControlledMockApollo([
      [entryQuery, permissionHandler],
      [enableMutation, enableHandler],
    ]);

    wrapper = shallowMountExtended(EntryApp, {
      apolloProvider: apollo.apolloProvider,
      propsData: { fullPath: 'my-group' },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      stubs: { GlButton },
    });
  };

  const findButton = () => wrapper.findByRole('button', { name: 'Enable with GitLab Credits' });
  const findPopover = () => wrapper.findComponent(GlPopover);
  const findModal = () => wrapper.findComponent(EnableWithCreditsModal);
  const findStatus = () => wrapper.findByRole('status');
  const rethrowApolloUpdateErrors = () => jest.runOnlyPendingTimers();

  beforeEach(() => {
    createComponent();
  });

  it('shows the page title', () => {
    expect(wrapper.findComponent(DetailLayout).props('heading')).toBe('Dependency firewall');
  });

  it('shows the offer', () => {
    expect(
      wrapper
        .findByRole('heading', { level: 2, name: 'Keep risky packages out of your builds' })
        .exists(),
    ).toBe(true);
    expect(wrapper.findByTestId('entry-offer-body').text()).toBe(
      "The Dependency Firewall checks each package a build installs against your group's policies: malware, vulnerabilities, licenses, deny and allow lists, and more.",
    );
  });

  it('shows the illustration as a decorative image', () => {
    const illustration = wrapper.findByTestId('entry-offer-illustration');

    expect(illustration.element.src).toBe('file-mock-empty-secure-md.svg');
    expect(illustration.attributes('alt')).toBe('');
  });

  it('shows the Common questions panel', () => {
    expect(wrapper.findComponent(CommonQuestions).exists()).toBe(true);
  });

  it('asks whether the user can turn the firewall on for the group', () => {
    expect(permissionHandler).toHaveBeenCalledWith({ fullPath: 'my-group' });
  });

  describe('while the permission loads', () => {
    it('shows no button', () => {
      expect(findButton().exists()).toBe(false);
    });
  });

  describe.each([
    ['cannot turn the firewall on', permissionResponse(false)],
    ['cannot see the group', { data: { group: null } }],
    ['reaches a backend without the permission field', permissionResponse(null)],
  ])('for someone who %s', (_, response) => {
    beforeEach(() => apollo.resolveQuery(entryQuery, response));

    it('shows the offer without the button or the dialog', () => {
      expect(wrapper.findByTestId('entry-offer-body').exists()).toBe(true);
      expect(findButton().exists()).toBe(false);
      expect(findModal().exists()).toBe(false);
    });

    it('reads the response without an error', () => {
      expect(rethrowApolloUpdateErrors).not.toThrow();
    });
  });

  describe('if the permission fails to load', () => {
    const error = new Error('Network error');

    beforeEach(() => apollo.rejectQuery(entryQuery, error));

    it('shows no button and reports the error', () => {
      expect(findButton().exists()).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });
  });

  describe('for someone who can turn the firewall on', () => {
    const expectIdle = () => {
      expect(findButton().attributes()).toMatchObject({ 'aria-busy': 'false' });
      expect(findButton().attributes('aria-disabled')).toBeUndefined();
      expect(findPopover().props('show')).toBe(false);
      expect(findStatus().text()).toBe('');
    };

    beforeEach(() => apollo.resolveQuery(entryQuery));

    it('shows the button with its tooltip', () => {
      expect(getBinding(findButton().element, 'gl-tooltip')).toBeDefined();
      expect(findButton().attributes('title')).toBe(
        "Turns it on with your subscription's GitLab Credits. Nothing is denied until a policy merges.",
      );
    });

    it('starts idle, with the dialog closed', () => {
      expectIdle();
      expect(findModal().props('visible')).toBe(false);
    });

    it('anchors the popover to the row around the button', () => {
      expect(findPopover().props('target')()).toBe(findButton().element.parentElement);
      expect(findPopover().props()).toMatchObject({
        placement: 'bottom',
        triggers: 'manual',
      });
    });

    describe('after selecting the button', () => {
      beforeEach(() => findButton().trigger('click'));

      it('opens the dialog', () => {
        expect(findModal().props('visible')).toBe(true);
      });

      describe('once the dialog is dismissed', () => {
        beforeEach(() => {
          findModal().vm.$emit('hide');
          return nextTick();
        });

        it('closes the dialog without turning the firewall on', () => {
          expect(findModal().props('visible')).toBe(false);
          expect(enableHandler).not.toHaveBeenCalled();
        });
      });

      describe('after confirming', () => {
        beforeEach(() => {
          findModal().vm.$emit('enable');
          return nextTick();
        });

        it('closes the dialog and turns the firewall on for the group', () => {
          expect(findModal().props('visible')).toBe(false);
          expect(enableHandler).toHaveBeenCalledWith({ groupPath: 'my-group' });
        });

        it('shows the button as busy and says the firewall is being enabled', () => {
          expect(findButton().attributes()).toMatchObject({
            'aria-busy': 'true',
            'aria-disabled': 'true',
          });
          expect(findPopover().props()).toMatchObject({
            show: true,
            title: 'Enabling dependency firewall',
          });
          expect(findPopover().text()).toBe(
            'Do not close this page until the dependency firewall is finished setting up.',
          );
          expect(
            findStatus()
              .findAll('p')
              .wrappers.map((line) => line.text()),
          ).toEqual([
            'Enabling dependency firewall',
            'Do not close this page until the dependency firewall is finished setting up.',
          ]);
        });

        it('takes the tooltip off the busy button', () => {
          expect(findButton().attributes('title')).toBeUndefined();
        });

        describe('with the busy button selected', () => {
          beforeEach(() => findButton().trigger('click'));

          it('keeps the dialog closed', () => {
            expect(findModal().props('visible')).toBe(false);
          });
        });

        describe('once the firewall is on', () => {
          beforeEach(() => apollo.resolveMutation(enableMutation));

          it('goes to Settings > Secure and keeps the button busy', () => {
            expect(visitUrl).toHaveBeenCalledWith('/groups/my-group/-/settings/secure');
            expect(findButton().attributes('aria-busy')).toBe('true');
            expect(createAlert).not.toHaveBeenCalled();
          });
        });

        describe.each([
          [
            'the firewall could not be turned on',
            () =>
              apollo.resolveMutation(
                enableMutation,
                enableResponse(['Dependency firewall could not be turned on.']),
              ),
          ],
          [
            'the request fails',
            () => apollo.rejectMutation(enableMutation, new Error('Network error')),
          ],
          [
            'the answer has no result',
            () =>
              apollo.resolveMutation(enableMutation, { data: { dependencyFirewallEnable: null } }),
          ],
        ])('if %s', (_, settle) => {
          beforeEach(settle);

          it('shows the failure alert and stays on the page', () => {
            expect(createAlert).toHaveBeenCalledWith({
              message: 'An error occurred while enabling the dependency firewall.',
              captureError: true,
              error: expect.any(Error),
            });
            expect(visitUrl).not.toHaveBeenCalled();
          });

          it('goes back to idle and keeps the alert', () => {
            expectIdle();
            expect(dismissAlert).not.toHaveBeenCalled();
          });

          describe('on the next attempt', () => {
            beforeEach(async () => {
              await findButton().trigger('click');
              findModal().vm.$emit('enable');
              await nextTick();
            });

            it('turns the firewall on again', () => {
              expect(enableHandler).toHaveBeenCalledTimes(2);
            });

            it('clears the failure alert', () => {
              expect(dismissAlert).toHaveBeenCalledTimes(1);
            });
          });
        });
      });
    });
  });
});
