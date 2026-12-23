import { parse } from 'yaml';
import { setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import securityCategories from 'test_fixtures/graphql/security_policies/integration/get_security_categories_and_attributes.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import getSecurityCategoriesAndAttributes from '../fixture_variants/get_security_categories_and_attributes';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

// Records pinned by the 'with security categories and attributes' context of
// ee/spec/frontend/fixtures/security_policies_integration.rb.
const CATEGORIES = securityCategories.data.group.securityCategories;
const categoryNamed = (name) => CATEGORIES.find((category) => category.name === name);
const attributeNamed = (categoryName, name) =>
  categoryNamed(categoryName).securityAttributes.find((attribute) => attribute.name === name);

const MISSION_CRITICAL = attributeNamed('Business Impact', 'Mission Critical');
const BUSINESS_CRITICAL = attributeNamed('Business Impact', 'Business Critical');
const CHECKOUT = attributeNamed('Application', 'Checkout');
const PAYMENTS = attributeNamed('Application', 'Payments');

const experimentDataset = { enabledExperiments: '["security_attributes_policy_scope"]' };

const findPreview = () => screen.queryByTestId('rule-editor-preview-content');
const findScopeTypeListbox = () => screen.queryByTestId('project-scope-type');
const findExperimentNotice = () => screen.queryByTestId('experiment-notice');
const findRows = () => screen.queryAllByTestId('scope-attribute-row');
const findRow = (index) => findRows()[index] ?? null;
const findInRow = (index, testId) => {
  const row = findRow(index);
  return row ? within(row).queryByTestId(testId) : null;
};
const findCategoryListbox = (index = 0) => findInRow(index, 'category-dropdown');
const findIncludingSelector = (index = 0) => findInRow(index, 'including-selector');
const findExcludingSelector = (index = 0) => findInRow(index, 'excluding-selector');
const findToggle = (container) => container?.querySelector('.gl-new-dropdown-toggle') ?? null;
// Polled, so a selector rather than a role query, which computes styles on every poll.
const findOptions = (container) => [...(container?.querySelectorAll('[role="option"]') ?? [])];
const findOptionTexts = (container) => findOptions(container).map((option) => getText(option));
const findCategoriesAlert = () =>
  screen.queryByText('Failed to load security categories')?.closest('.gl-alert') ?? null;

// The preview nests the policy under its type: `<type>: [policy]`.
const previewScope = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy.policy_scope;
};

const idOf = ({ id }) => ({ id: getIdFromGraphQLId(id) });

// Opens the listbox through its toggle, as a user would, then picks the item.
const pickIn = async (findListbox, value) => {
  const listbox = await waitForElement(findListbox);
  const toggle = findToggle(listbox);

  if (toggle.getAttribute('aria-expanded') !== 'true') {
    toggle.click();
  }

  await waitAndClick(
    () => findListbox()?.querySelector(`[data-testid="listbox-item-${value}"]`) ?? null,
  );
};

const chooseAttributesScope = () => pickIn(findScopeTypeListbox, 'security_categories');

const waitForScope = (expected) =>
  waitForAssertion(() => {
    expect(previewScope()).toEqual(expected);
  });

const mountGroupEditor = async () => {
  mountPolicyEditor({ fullPath: GROUP_PATH, policy: null, dataset: experimentDataset });
  await waitForElement(findScopeTypeListbox);
};

describe('Policy editor security attribute scope', () => {
  describe('with the security categories loaded', () => {
    setupBeforeEach(async () => {
      await mountGroupEditor();
      await chooseAttributesScope();
      // Categories load once the row mounts; waiting here keeps that boot out of the tests.
      await waitForAssertion(() => {
        expect(findOptions(findCategoryListbox())).not.toHaveLength(0);
      });
    });

    it('offers the supported categories only', () => {
      expect(getText(findScopeTypeListbox())).toContain('security attributes');
      expect(findExperimentNotice()).not.toBe(null);
      expect(findOptionTexts(findCategoryListbox())).toEqual([
        'Business Impact',
        'Application',
        'Business Unit',
      ]);
    });

    it('writes the attributes picked under the category key', async () => {
      await pickIn(findCategoryListbox, 'business_impact');
      await pickIn(findIncludingSelector, MISSION_CRITICAL.id);
      await pickIn(findIncludingSelector, BUSINESS_CRITICAL.id);

      await waitForScope({
        business_impact: { including: [idOf(MISSION_CRITICAL), idOf(BUSINESS_CRITICAL)] },
      });
    });

    it('filters the attributes of the category by the search term', async () => {
      await pickIn(findCategoryListbox, 'application');
      findToggle(findIncludingSelector()).click();
      await waitForAssertion(() => {
        expect(findOptionTexts(findIncludingSelector())).toEqual([CHECKOUT.name, PAYMENTS.name]);
      });

      await waitAndSetValue(
        () =>
          findIncludingSelector()?.querySelector('[data-testid="listbox-search-input"]') ?? null,
        'Pay',
      );

      await waitForAssertion(() => {
        expect(findOptionTexts(findIncludingSelector())).toEqual([PAYMENTS.name]);
      });
    });

    it('writes the attributes picked as exceptions', async () => {
      await pickIn(findCategoryListbox, 'business_impact');
      await pickIn(findIncludingSelector, MISSION_CRITICAL.id);
      await pickIn(() => findInRow(0, 'exception-dropdown'), 'excluding');
      await pickIn(findExcludingSelector, BUSINESS_CRITICAL.id);

      await waitForScope({
        business_impact: {
          including: [idOf(MISSION_CRITICAL)],
          excluding: [idOf(BUSINESS_CRITICAL)],
        },
      });
    });

    it('disables the attribute dropdown for a category with no attributes', async () => {
      await pickIn(findCategoryListbox, 'business_unit');

      await waitForAssertion(() => {
        expect(getText(findToggle(findCategoryListbox()))).toBe('Business Unit');
        // GlButton marks a disabled toggle with `aria-disabled` instead of `disabled`.
        expect(findToggle(findIncludingSelector()).getAttribute('aria-disabled')).toBe('true');
      });
    });

    it('disables the categories other rows use in a new row', async () => {
      await pickIn(findCategoryListbox, 'business_impact');
      await waitAndClick(() => screen.queryByTestId('add-row'));

      const secondRowOption = (value) =>
        findCategoryListbox(1)?.querySelector(`[data-testid="listbox-item-${value}"]`) ?? null;

      await waitForAssertion(() => {
        expect(secondRowOption('business_impact').getAttribute('aria-disabled')).toBe('true');
        expect(secondRowOption('application').getAttribute('aria-disabled')).not.toBe('true');
      });
    });
  });

  describe('when the security categories fail to load', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getSecurityCategoriesAndAttributes).graphqlError();
      await mountGroupEditor();
    });

    it('shows an alert and offers no category', async () => {
      await chooseAttributesScope();

      await waitForElement(findCategoriesAlert);
      expect(findCategoryListbox()).not.toBe(null);
      expect(findOptions(findCategoryListbox())).toHaveLength(0);
    });
  });
});
