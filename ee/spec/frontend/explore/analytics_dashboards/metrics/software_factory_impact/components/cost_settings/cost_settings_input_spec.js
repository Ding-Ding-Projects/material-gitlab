import { GlBadge, GlFormInputGroup, GlLoadingIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import CostSettingsInput from 'ee/explore/analytics_dashboards/metrics/software_factory_impact/components/cost_settings/cost_settings_input.vue';

const headcountReference = { value: 42, actionText: 'Use counted value' };
const creditPriceReference = { value: 0.04, badgeText: 'List price', badgeVariant: 'neutral' };
const suggestionReference = {
  value: 200000,
  badgeText: 'Typical figure',
  actionText: 'Use a typical figure',
};

describe('CostSettingsInput', () => {
  let wrapper;

  const createComponent = ({ props = {}, attachTo } = {}) => {
    wrapper = mountExtended(CostSettingsInput, {
      attachTo,
      propsData: {
        label: 'Engineering headcount',
        ...props,
      },
    });
  };

  const findInput = () => wrapper.findByTestId('cost-settings-input-field');
  const findBadge = () => wrapper.findComponent(GlBadge);
  const findAction = () => wrapper.findComponentByTestId('cost-settings-input-action');
  const findStateText = () => wrapper.findByTestId('cost-settings-input-state');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const lastEmit = () => wrapper.emitted('input').at(-1)[0];
  const emittedApply = () => wrapper.emitted('apply-reference');

  const typeText = async (text) => {
    findInput().element.value = text;
    await findInput().trigger('input');
  };

  const costValue = (value, usesReference = false) => ({ value, usesReference });
  const prefilled = { mode: 'prefilled', reference: headcountReference };
  const placeholderDefault = {
    mode: 'placeholderDefault',
    type: 'currency',
    precision: 4,
    reference: creditPriceReference,
  };
  const suggestion = { mode: 'suggestion', type: 'currency', reference: suggestionReference };
  const noReference = { mode: 'noReference', type: 'currency' };
  const reloadReference = async () => {
    await wrapper.setProps({ referenceLoading: true });
    await wrapper.setProps({ referenceLoading: false });
  };
  const blur = () => findInput().trigger('blur');

  describe('display by mode', () => {
    const counted = { ...prefilled, reference: { ...headcountReference, badgeText: 'Counted' } };
    const defaultBadge = { placeholder: '0.04', badge: 'List price', badgeVariant: 'neutral' };
    const disabledAction = { actionVariant: 'default', actionDisabled: 'true' };
    const enabledAction = { actionVariant: 'default' };

    it.each`
      state                               | props                                | value                      | expected
      ${'prefilled reference'}            | ${prefilled}                         | ${costValue(null, true)}   | ${{ text: '42', ...disabledAction }}
      ${'prefilled edit'}                 | ${prefilled}                         | ${costValue(50)}           | ${{ text: '50', ...enabledAction }}
      ${'prefilled edit equal to ref'}    | ${prefilled}                         | ${costValue(42)}           | ${{ text: '42', ...enabledAction }}
      ${'prefilled without reference'}    | ${{ ...prefilled, reference: null }} | ${costValue(null, true)}   | ${{}}
      ${'prefilled with badge text'}      | ${counted}                           | ${costValue(null, true)}   | ${{ text: '42', badge: 'Counted', badgeVariant: 'info', ...disabledAction }}
      ${'prefilled edit with badge text'} | ${counted}                           | ${costValue(50)}           | ${{ text: '50', ...enabledAction }}
      ${'saved placeholder default'}      | ${placeholderDefault}                | ${costValue(null, true)}   | ${defaultBadge}
      ${'edit equal to the default'}      | ${placeholderDefault}                | ${costValue(0.04)}         | ${{ text: '0.04', placeholder: '0.04' }}
      ${'empty suggestion'}               | ${suggestion}                        | ${costValue(null)}         | ${{ actionVariant: 'link' }}
      ${'saved suggestion'}               | ${suggestion}                        | ${costValue(200000, true)} | ${{ text: '200000.00', badge: 'Typical figure', badgeVariant: 'warning' }}
      ${'no-reference field'}             | ${noReference}                       | ${costValue(null)}         | ${{}}
    `('renders $state', ({ props, value, expected }) => {
      const {
        text = '',
        placeholder = '',
        badge,
        badgeVariant,
        actionVariant,
        actionDisabled,
      } = expected;
      createComponent({ props: { ...props, ...value } });

      const inputGroup = wrapper.findComponent(GlFormInputGroup);
      expect(inputGroup.classes()).toContain('gl-form-input-md');
      expect(inputGroup.element.parentElement.classList.contains('gl-flex-wrap')).toBe(true);
      expect(findInput().element.value).toBe(text);
      expect(findInput().attributes('placeholder')).toBe(placeholder);
      expect(findBadge().exists()).toBe(Boolean(badge));
      expect(findAction().exists()).toBe(Boolean(actionVariant));
      expect(findStateText().text()).toBe(badge ?? '');

      if (badge) {
        expect(findBadge().text()).toBe(badge);
        expect(findBadge().props('variant')).toBe(badgeVariant);
        expect(findBadge().element.parentElement).toBe(inputGroup.element.parentElement);
        expect(findInput().attributes('aria-describedby')).toContain(
          findStateText().attributes('id'),
        );
      } else {
        expect(findInput().attributes('aria-describedby')).toBeUndefined();
      }

      if (actionVariant) {
        expect(findAction().text()).toBe(props.reference.actionText);
        expect(findAction().props('variant')).toBe(actionVariant);
        expect(findAction().props('size')).toBe(actionVariant === 'default' ? 'small' : 'medium');
        expect(findAction().attributes('aria-disabled')).toBe(actionDisabled);
        expect(findAction().element.parentElement).toBe(inputGroup.element.parentElement);
      }
    });
  });

  describe('reference action accessible name', () => {
    it.each`
      actionAriaLabel                 | expectedName
      ${'Use list price for credits'} | ${'Use list price for credits'}
      ${undefined}                    | ${'Use list price'}
      ${''}                           | ${'Use list price'}
    `(
      'uses "$expectedName" with an override of $actionAriaLabel',
      ({ actionAriaLabel, expectedName }) => {
        createComponent({
          props: {
            ...prefilled,
            reference: { ...headcountReference, actionText: 'Use list price', actionAriaLabel },
            value: 50,
          },
        });

        expect(findAction().text()).toBe('Use list price');
        expect(findAction().attributes('aria-label')).toBe(expectedName);
      },
    );
  });

  describe('input events', () => {
    it.each`
      state                              | props                 | value   | firstText | text        | expectedValue
      ${'typing in a prefilled field'}   | ${prefilled}          | ${null} | ${null}   | ${'50'}     | ${50}
      ${'typing zero'}                   | ${prefilled}          | ${null} | ${null}   | ${'0'}      | ${0}
      ${'typing the reference'}          | ${prefilled}          | ${42}   | ${'4'}    | ${'42'}     | ${42}
      ${'clearing a prefilled field'}    | ${prefilled}          | ${null} | ${'4'}    | ${''}       | ${null}
      ${'clearing a saved default'}      | ${placeholderDefault} | ${null} | ${'0.05'} | ${''}       | ${null}
      ${'typing over a suggestion'}      | ${suggestion}         | ${null} | ${null}   | ${'150000'} | ${150000}
      ${'clearing a suggestion field'}   | ${suggestion}         | ${null} | ${'1'}    | ${''}       | ${null}
      ${'clearing a no-reference field'} | ${noReference}        | ${null} | ${'1'}    | ${''}       | ${null}
    `(
      'emits $expectedValue after $state',
      async ({ props, value, firstText, text, expectedValue }) => {
        createComponent({ props: { ...props, value } });
        if (firstText !== null) await typeText(firstText);
        await typeText(text);

        expect(lastEmit()).toBe(expectedValue);
      },
    );

    it.each`
      state                    | props         | value
      ${'a prefilled edit'}    | ${prefilled}  | ${50}
      ${'an equal amount'}     | ${prefilled}  | ${42}
      ${'an empty suggestion'} | ${suggestion} | ${null}
      ${'a typed suggestion'}  | ${suggestion} | ${150000}
    `('emits only apply-reference on action click for $state', async ({ props, value }) => {
      createComponent({ props: { ...props, value } });
      await findAction().trigger('click');

      expect(emittedApply()).toHaveLength(1);
      expect(wrapper.emitted('input')).toBeUndefined();
    });

    it('never emits usesReference from typing', async () => {
      createComponent({ props: { ...suggestion, ...costValue(200000, true) } });
      await typeText('150000');

      expect(wrapper.emitted('input')).toEqual([[150000]]);
    });
  });

  describe('applying a suggestion', () => {
    beforeEach(() => {
      createComponent({ props: suggestion });
    });

    it('fills in the amount and replaces the action with a badge after the parent applies it', async () => {
      await findAction().trigger('click');
      await wrapper.setProps({ value: suggestionReference.value, usesReference: true });

      expect(findInput().element.value).toBe('200000.00');
      expect(findBadge().text()).toBe('Typical figure');
      expect(findBadge().props('variant')).toBe('warning');
      expect(findAction().exists()).toBe(false);
    });

    it('keeps the action and hides the badge after typing the suggested amount', async () => {
      await typeText('200000');
      await wrapper.setProps({ value: lastEmit() });

      expect(lastEmit()).toBe(200000);
      expect(findBadge().exists()).toBe(false);
      expect(findAction().exists()).toBe(true);

      await findAction().trigger('click');

      expect(emittedApply()).toHaveLength(1);
    });
  });

  describe('description', () => {
    beforeEach(() => {
      createComponent({ props: { description: 'Help text' } });
    });

    it('renders the description and references it', () => {
      expect(wrapper.text()).toContain('Help text');

      const describedBy = findInput().attributes('aria-describedby').split(' ');
      const descriptionId = describedBy.find((id) => id.endsWith('-description'));

      expect(wrapper.find(`[id="${descriptionId}"]`).text()).toBe('Help text');
    });
  });

  describe('accessible descriptions with a reference badge', () => {
    const invalidFeedback = 'Too many decimals.';
    const describedTexts = () =>
      findInput()
        .attributes('aria-describedby')
        .split(' ')
        .map((id) => wrapper.find(`[id="${id}"]`).text());

    beforeEach(() => {
      createComponent({
        props: {
          mode: 'suggestion',
          reference: suggestionReference,
          description: 'Help text',
          invalidFeedback,
          value: 200000,
          usesReference: true,
        },
      });
    });

    it('keeps the help text and feedback linked after the badge disappears', async () => {
      expect(describedTexts()).toEqual(['Help text', 'Typical figure', invalidFeedback]);

      await wrapper.setProps({ value: 200001, usesReference: false });

      expect(describedTexts()).toEqual(['Help text', invalidFeedback]);
    });
  });

  describe('async reference', () => {
    beforeEach(() => {
      createComponent({
        props: {
          mode: 'prefilled',
          reference: null,
          referenceLoading: true,
          referenceLoadingLabel: 'Loading counted value',
          description: 'Help text',
        },
      });
    });

    it('disables the input and displays an accessible inline loading icon instead of the badge or action', () => {
      const input = findInput();
      const loadingIcon = findLoadingIcon();

      expect(input.element.disabled).toBe(true);
      expect(wrapper.get('label').attributes('for')).toBe(input.attributes('id'));
      expect(wrapper.text()).toContain('Help text');
      expect(loadingIcon.props()).toMatchObject({ size: 'sm', inline: true });
      expect(loadingIcon.attributes('aria-label')).toBe('Loading counted value');
      expect(loadingIcon.element.parentElement).toBe(
        wrapper.findComponent(GlFormInputGroup).element.parentElement,
      );
      expect(findBadge().exists()).toBe(false);
      expect(findAction().exists()).toBe(false);
    });

    it('enables the same input and displays the reference after loading', async () => {
      const { element } = findInput();
      await wrapper.setProps({ reference: headcountReference, referenceLoading: false });

      expect(findLoadingIcon().exists()).toBe(false);
      expect(findInput().element).toBe(element);
      expect(element.disabled).toBe(false);
      expect(element.value).toBe('42');
      expect(findAction().exists()).toBe(true);
    });
  });

  describe('when a prefilled input is focused before the reference starts loading', () => {
    beforeEach(async () => {
      createComponent({
        props: { mode: 'prefilled', value: null, reference: null },
        attachTo: document.body,
      });
      findInput().element.focus();
      await wrapper.setProps({ referenceLoading: true });
    });

    it('displays the reference after loading ends', async () => {
      expect(document.activeElement).toBe(findInput().element);

      await wrapper.setProps({ reference: { value: 42 }, referenceLoading: false });

      expect(findInput().element.value).toBe('42');
    });
  });

  describe('native bad input', () => {
    const invalidFeedback = 'Enter a number.';

    it('emits NaN instead of using the reference and links the form feedback after blur', async () => {
      createComponent({ props: prefilled });
      // jsdom sanitizes invalid assignments without setting badInput, unlike browser typing.
      jest.spyOn(findInput().element.validity, 'badInput', 'get').mockReturnValue(true);
      await typeText('');

      expect(lastEmit()).toBeNaN();
      await wrapper.setProps({ value: lastEmit(), invalidFeedback });
      await blur();

      const describedBy = findInput().attributes('aria-describedby').split(' ');
      const feedbackId = describedBy.find((id) => id.endsWith('-invalid-feedback'));
      expect(wrapper.find(`[id="${feedbackId}"]`).text()).toBe(invalidFeedback);
      expect(findInput().attributes('aria-invalid')).toBe('true');
      expect(findInput().element.value).toBe('');

      await wrapper.setProps({ value: null, invalidFeedback: '' });

      expect(findInput().element.value).toBe('42');
      expect(findInput().attributes('aria-invalid')).not.toBe('true');
    });
  });

  describe('an amount that fails a form check', () => {
    it('keeps the exact amount and its feedback after blur and loading', async () => {
      const invalidFeedback = 'Too many decimals.';
      createComponent({ props: { ...noReference, min: 0, precision: 2 } });
      await typeText('0.045');

      expect(findInput().element.validity.stepMismatch).toBe(true);
      await wrapper.setProps({ value: lastEmit(), invalidFeedback });
      await blur();
      await reloadReference();

      expect(findInput().element.value).toBe('0.045');
      expect(wrapper.text()).toContain(invalidFeedback);
    });

    it('shows the exact amount supplied by the parent instead of a rounded one', () => {
      createComponent({ props: { type: 'currency', precision: 2, value: 0.045 } });

      expect(findInput().element.value).toBe('0.045');
    });
  });

  describe('currency formatting', () => {
    beforeEach(() => {
      createComponent({
        props: {
          type: 'currency',
          mode: 'prefilled',
          reference: { value: 200000, actionText: 'Use counted value' },
        },
      });
    });

    it('renders the dollar prefix', () => {
      expect(wrapper.text()).toContain('$');
    });
  });

  describe('number input attributes', () => {
    it.each([
      [0, '1'],
      [2, '0.01'],
      [4, '0.0001'],
    ])('uses native numeric constraints with precision %i', (precision, step) => {
      createComponent({ props: { type: 'number', min: 1, precision } });

      expect(findInput().attributes()).toMatchObject({ type: 'number', min: '1', step });
      expect(wrapper.text()).not.toContain('$');
    });
  });
});
