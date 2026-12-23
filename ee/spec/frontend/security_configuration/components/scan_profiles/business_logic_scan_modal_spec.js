import { GlModal } from '@gitlab/ui';
import { screen, fireEvent, waitFor } from '@testing-library/dom';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import BusinessLogicScanModal from 'ee/security_configuration/components/scan_profiles/business_logic_scan_modal.vue';

describe('BusinessLogicScanModal', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(BusinessLogicScanModal, {
      propsData: { visible: true, ...props },
      stubs: { GlModal },
    });
  };

  const findEstimate = () => wrapper.findByTestId('scan-estimate');

  it('shows the estimate label before the scan starts', () => {
    createComponent({ estimate: { state: 'RANGE', label: 'About 160-370 credits' } });

    expect(findEstimate().text()).toBe('About 160-370 credits');
  });

  it.each([{ state: 'NOT_MEASURED', label: 'Not measured' }, null])(
    'explains that no estimate is available for %j',
    (estimate) => {
      createComponent({ estimate });

      expect(findEstimate().text()).toBe(
        'No estimate is available for the selected model and effort yet.',
      );
    },
  );

  it('mentions the model set in the GitLab Duo model settings', () => {
    createComponent();

    expect(wrapper.text()).toContain('AI model set in your GitLab Duo model settings');
  });

  it('says the scan uses GitLab Credits from the subscription', () => {
    createComponent();

    expect(wrapper.text()).toContain('The scan uses GitLab Credits from your subscription.');
  });

  describe('with the real modal', () => {
    beforeEach(() => {
      wrapper = mountExtended(BusinessLogicScanModal, {
        propsData: { visible: true, estimate: null },
        attachTo: document.body,
        stubs: { transition: false },
      });
    });

    describe('when Start scan is clicked', () => {
      it('emits confirm', async () => {
        await fireEvent.click(await screen.findByRole('button', { name: 'Start scan' }));

        expect(wrapper.emitted('confirm')).toHaveLength(1);
      });
    });

    describe('when Cancel is clicked', () => {
      it('does not confirm', async () => {
        await fireEvent.click(await screen.findByRole('button', { name: 'Cancel' }));
        await waitForPromises();

        expect(wrapper.emitted('confirm')).toBeUndefined();
      });

      it('emits cancel', async () => {
        await fireEvent.click(await screen.findByRole('button', { name: 'Cancel' }));
        await waitFor(() => expect(wrapper.emitted('cancel')).toHaveLength(1));
      });
    });

    describe('when the modal is hidden', () => {
      it('emits cancel', () => {
        wrapper.findComponent(GlModal).vm.$emit('hidden');

        expect(wrapper.emitted('cancel')).toHaveLength(1);
      });
    });
  });
});
