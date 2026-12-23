import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlModal } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ClaudeDisableModal from 'ee/ai/integrations/components/claude_disable_modal.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';

describe('ClaudeDisableModal', () => {
  let wrapper;
  let disableResolver;
  let settleDisable;

  const createComponent = ({ visible = true } = {}) => {
    disableResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleDisable = { resolve, reject };
        }),
    );
    const { apolloProvider } = createControlledMockApollo([], {
      Mutation: { claudeIntegrationDisable: disableResolver },
    });

    wrapper = shallowMountExtended(ClaudeDisableModal, {
      apolloProvider,
      propsData: { groupFullPath: GROUP_PATH, visible },
      stubs: { GlModal: stubComponent(GlModal, { template: '<div><slot></slot></div>' }) },
    });
  };

  const disabledPayload = (attributes) => ({
    __typename: 'ClaudeIntegrationDisablePayload',
    claudeIntegration: {
      __typename: 'ClaudeIntegration',
      id: GROUP_PATH,
      enabled: false,
      boundary: 'ALL',
    },
    errors: [],
    ...attributes,
  });

  const findModal = () => wrapper.findComponent(GlModal);
  const findError = () => wrapper.findComponent(GlAlert);
  const isLoading = () => findModal().props('actionPrimary').attributes.loading;
  const isCancelDisabled = () => findModal().props('actionCancel').attributes.disabled;
  const hide = (trigger) => {
    const event = { trigger, preventDefault: jest.fn() };

    findModal().vm.$emit('hide', event);

    return event;
  };
  const confirm = () => findModal().vm.$emit('primary', { preventDefault: jest.fn() });

  describe('before it is made visible', () => {
    beforeEach(() => {
      createComponent({ visible: false });
    });

    it('stays closed', () => {
      expect(findModal().props('visible')).toBe(false);
    });
  });

  describe('once visible', () => {
    beforeEach(() => {
      createComponent();
    });

    it('asks whether to disable the integration, with the dangerous action named', () => {
      expect(findModal().props()).toMatchObject({
        visible: true,
        size: 'sm',
        title: 'Disable the Claude integration?',
        actionPrimary: {
          text: 'Disable integration',
          attributes: { variant: 'danger', loading: false },
        },
        actionCancel: { text: 'Cancel', attributes: { disabled: false } },
      });
    });

    it.each(['cancel', 'esc', 'backdrop', 'headerclose'])('can be closed with %s', (trigger) => {
      expect(hide(trigger).preventDefault).not.toHaveBeenCalled();
    });

    it('says what disabling does, with no error', () => {
      expect(findModal().text()).toBe(
        'Claude can no longer work in this group. Members stay connected, and your setup is kept, so you can enable Claude again later.',
      );
      expect(findError().exists()).toBe(false);
    });

    it('tells its host about a change of visibility and about being hidden', () => {
      findModal().vm.$emit('change', false);
      findModal().vm.$emit('hidden');

      expect(wrapper.emitted('change')).toEqual([[false]]);
      expect(wrapper.emitted('hidden')).toHaveLength(1);
    });

    it('disables nothing before it is confirmed', () => {
      expect(disableResolver).not.toHaveBeenCalled();
    });

    it('stays open on confirmation, for its host to close', () => {
      const event = { preventDefault: jest.fn() };

      findModal().vm.$emit('primary', event);

      expect(event.preventDefault).toHaveBeenCalledTimes(1);
    });

    describe('once confirmed', () => {
      beforeEach(async () => {
        confirm();
        await Vue.nextTick();
      });

      it('disables Claude for the group and shows that it is working', () => {
        expect(disableResolver).toHaveBeenCalledTimes(1);
        expect(disableResolver).toHaveBeenCalledWith(
          {},
          { groupPath: GROUP_PATH },
          expect.anything(),
          expect.anything(),
        );
        expect(isLoading()).toBe(true);
      });

      it.each(['cancel', 'esc', 'backdrop', 'headerclose'])(
        'cannot be closed with %s, and says so on Cancel',
        (trigger) => {
          expect(hide(trigger).preventDefault).toHaveBeenCalledTimes(1);
          expect(isCancelDisabled()).toBe(true);
        },
      );

      it('can still be closed by its host', () => {
        expect(hide(null).preventDefault).not.toHaveBeenCalled();
      });

      it('ignores a second confirmation', async () => {
        confirm();
        await Vue.nextTick();

        expect(disableResolver).toHaveBeenCalledTimes(1);
      });

      describe('and Claude is disabled', () => {
        beforeEach(async () => {
          settleDisable.resolve(disabledPayload());
          await waitForPromises();
        });

        it('tells its host once, and stays loading for the host to close it or leave', () => {
          expect(wrapper.emitted('disabled')).toHaveLength(1);
          expect(findError().exists()).toBe(false);
          expect(isLoading()).toBe(true);
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });

        it('stays closed to the user until its host decides', () => {
          expect(hide('esc').preventDefault).toHaveBeenCalledTimes(1);
        });

        it('is ready for another round once its host has closed it', async () => {
          findModal().vm.$emit('hidden');
          await Vue.nextTick();

          expect(isLoading()).toBe(false);
          expect(isCancelDisabled()).toBe(false);
          expect(wrapper.emitted('hidden')).toHaveLength(1);
        });
      });

      describe.each([
        [
          'the answer carries an error',
          () => settleDisable.resolve(disabledPayload({ errors: ['not_allowed'] })),
          0,
        ],
        ['there is no answer', () => settleDisable.resolve(null), 0],
        ['the request fails', () => settleDisable.reject(new Error('QuotaExceededError')), 1],
      ])('and %s', (_, settle, reports) => {
        beforeEach(async () => {
          settle();
          await waitForPromises();
        });

        it('stays open and says so with our own text, in place', () => {
          expect(findError().text()).toBe('Could not disable Claude. Try again.');
          expect(findError().props()).toMatchObject({ variant: 'danger', dismissible: false });
          expect(wrapper.emitted('disabled')).toBeUndefined();
          expect(wrapper.emitted('change')).toBeUndefined();
        });

        it('reports only a failed request', () => {
          expect(Sentry.captureException).toHaveBeenCalledTimes(reports);
        });

        it.each(['cancel', 'esc', 'backdrop', 'headerclose'])(
          'can be closed with %s',
          (trigger) => {
            expect(hide(trigger).preventDefault).not.toHaveBeenCalled();
            expect(isCancelDisabled()).toBe(false);
          },
        );

        it('opens without the error the next time', async () => {
          findModal().vm.$emit('hidden');
          await Vue.nextTick();

          expect(findError().exists()).toBe(false);
        });

        describe('and it is confirmed again', () => {
          beforeEach(async () => {
            confirm();
            await Vue.nextTick();
          });

          it('tries again, without the error while it is working', () => {
            expect(disableResolver).toHaveBeenCalledTimes(2);
            expect(isLoading()).toBe(true);
            expect(findError().exists()).toBe(false);
          });

          it('tells its host once Claude is disabled', async () => {
            settleDisable.resolve(disabledPayload());
            await waitForPromises();

            expect(wrapper.emitted('disabled')).toHaveLength(1);
            expect(findError().exists()).toBe(false);
          });
        });
      });
    });
  });
});
