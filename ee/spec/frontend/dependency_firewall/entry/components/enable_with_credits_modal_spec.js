import { GlLink, GlModal } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import EnableWithCreditsModal from 'ee/dependency_firewall/entry/components/enable_with_credits_modal.vue';

describe('EnableWithCreditsModal', () => {
  let wrapper;

  const createComponent = ({ visible = true } = {}) => {
    wrapper = shallowMountExtended(EnableWithCreditsModal, {
      propsData: { visible },
      stubs: { GlModal, GlLink },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);

  describe('with the dialog open', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the title and the two actions', () => {
      expect(findModal().props()).toMatchObject({
        visible: true,
        title: 'Enable Dependency Firewall with GitLab Credits',
        actionPrimary: { text: 'Enable Dependency Firewall', attributes: { variant: 'confirm' } },
        actionCancel: { text: 'Cancel' },
      });
    });

    it('keeps the first focus on the dialog, before its text', () => {
      expect(findModal().props('noFocusOnShow')).toBe(true);
    });

    it('explains how GitLab Credits are used', () => {
      expect(
        wrapper
          .findByText(
            'You pay for Dependency Firewall through GitLab Credits. Usage across all projects and subgroups is combined.',
          )
          .exists(),
      ).toBe(true);
      expect(wrapper.findAllByRole('listitem').wrappers.map((item) => item.text())).toEqual([
        'Dependency Firewall uses GitLab Credits for each unique artifact it checks in a month. Each package version counts once a month, however often builds install it.',
        'Credits are drawn from your Monthly Commitment Pool first.',
      ]);
    });

    it('links to the docs in a new tab', () => {
      expect(
        wrapper
          .findByRole('link', { name: 'How does Dependency Firewall use GitLab Credits?' })
          .attributes(),
      ).toMatchObject({
        href: '/help/user/application_security/dependency_firewall/_index',
        target: '_blank',
      });
    });

    it('emits enable on the primary action', () => {
      findModal().vm.$emit('primary');

      expect(wrapper.emitted('enable')).toHaveLength(1);
    });

    it('emits hide once the dialog is hidden', () => {
      findModal().vm.$emit('hidden');

      expect(wrapper.emitted('hide')).toHaveLength(1);
    });
  });

  describe('with the dialog closed', () => {
    beforeEach(() => {
      createComponent({ visible: false });
    });

    it('keeps the modal hidden', () => {
      expect(findModal().props('visible')).toBe(false);
    });
  });
});
