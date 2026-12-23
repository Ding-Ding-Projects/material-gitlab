import { parse } from 'yaml';
import { screen } from '@testing-library/vue';
import { waitForElement } from './dom_helpers';

export const findPreview = () => screen.queryByTestId('rule-editor-preview-content');
export const findScopeTypeListbox = () => screen.queryByTestId('project-scope-type');
export const findListboxItem = (value) => screen.queryByTestId(`listbox-item-${value}`);

// The preview nests the policy under its type: `<type>: [policy]`.
export const previewScope = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy.policy_scope;
};

// Opens the listbox the item belongs to, so the pick goes through its toggle like a user's.
export const pick = async (value) => {
  const item = await waitForElement(() => findListboxItem(value));
  const toggle = item.closest('.gl-new-dropdown').querySelector('.gl-new-dropdown-toggle');

  if (toggle.getAttribute('aria-expanded') !== 'true') {
    toggle.click();
  }

  item.click();
};
