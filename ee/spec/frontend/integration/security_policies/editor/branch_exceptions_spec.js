import { parse } from 'yaml';
import { screen, within } from '@testing-library/vue';
import {
  APPROVAL_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { PROJECT_PATH, mountPolicyEditor } from '../test_setup';

const OTHER_PROJECT_PATH = 'flightjs/other';

const findPreview = () => screen.queryByTestId('rule-editor-preview-content');
const findRule = () => screen.queryByTestId('rule-0');
const findConfigRadio = (value) =>
  document.querySelector(`[data-testid="enforcement-selection"] input[value="${value}"]`);

// The preview nests the policy under its type: `<type>: [policy]`.
const previewRule = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy.rules[0];
};

// The header names the exception branches menu; the toggle points at it through `aria-controls`.
const findBranchesMenu = () =>
  screen.queryByText('Exception branches')?.closest('[data-testid="base-dropdown-menu"]') ?? null;
const findBranchesToggle = () => {
  const menu = findBranchesMenu();
  return menu ? document.querySelector(`[aria-controls="${menu.id}"]`) : null;
};
const isOpen = (toggle) => toggle.getAttribute('aria-expanded') === 'true';
// GlTruncate wraps the path in left-to-right marks, which are not part of the text a user reads.
const findListedBranches = () =>
  within(findBranchesMenu())
    .queryAllByRole('option')
    .map((option) => getText(option).replace(/\u200e/g, ''));
const findOpenBranchesFooterButton = () => {
  const toggle = findBranchesToggle();
  return toggle && isOpen(toggle) ? within(findBranchesMenu()).queryByTestId('add-button') : null;
};

// GlModal portals out of the editor and stays in the DOM once rendered, so only a shown one counts.
const findModal = () => {
  const modal = document.getElementById('branch-exceptions-modal');
  return modal?.classList.contains('show') ? modal : null;
};
const findInModal = (testId) => {
  const modal = findModal();
  return modal ? within(modal).queryByTestId(testId) : null;
};
const findModalTextarea = () => findModal()?.querySelector('textarea') ?? null;
const findModalTitle = () => findModal()?.querySelector('.modal-title') ?? null;

// Opens the rule's exception type listbox through its toggle, as a user would.
const chooseExceptions = async () => {
  const item = await waitForElement(
    () => findRule()?.querySelector('[data-testid="listbox-item-exception"]') ?? null,
  );
  item.closest('.gl-new-dropdown').querySelector('.gl-new-dropdown-toggle').click();
  item.click();
  await waitForElement(findBranchesToggle);
};

const openBranchesDropdown = async () => {
  const toggle = await waitForElement(findBranchesToggle);
  if (!isOpen(toggle)) toggle.click();
  await waitForElement(findOpenBranchesFooterButton);
};

const closeBranchesDropdown = async () => {
  const toggle = await waitForElement(findBranchesToggle);
  if (isOpen(toggle)) toggle.click();
  await waitForAssertion(() => {
    expect(isOpen(findBranchesToggle())).toBe(false);
  });
};

const openModal = async () => {
  await openBranchesDropdown();
  findOpenBranchesFooterButton().click();
  await waitForElement(findModal);
};

const typeEntries = (entries) => waitAndSetValue(findModalTextarea, entries);

const addBranches = async (entries) => {
  await openModal();
  await typeEntries(entries);
  await waitAndClick(() => findInModal('add-button'));
};

const waitForBranchExceptions = (expected) =>
  waitForAssertion(() => {
    expect(previewRule().branch_exceptions).toEqual(expected);
  });

describe('Policy editor branch exceptions', () => {
  describe('on a project, new scan execution policy', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policy: null, policyType: SCAN_EXECUTION_POLICY_TYPE });
      // The rule builder only renders under the custom configuration type.
      await waitAndClick(() => findConfigRadio('custom'));
      await chooseExceptions();
    });

    it('opens the regular branches modal from the empty exception branches dropdown', async () => {
      await openBranchesDropdown();

      expect(getText(findBranchesMenu())).toContain('There are no exception branches yet.');
      expect(getText(findOpenBranchesFooterButton())).toBe('Add branches');

      findOpenBranchesFooterButton().click();

      await waitForAssertion(() => {
        expect(getText(findModalTitle())).toBe('Add regular branches');
      });
    });

    it('lists the branches added and writes them to the rule once the dropdown closes', async () => {
      await addBranches(`main, release@${OTHER_PROJECT_PATH}`);

      await waitForAssertion(() => {
        expect(findModal()).toBe(null);
        expect(findListedBranches()).toEqual([
          `main ${PROJECT_PATH}`,
          `release ${OTHER_PROJECT_PATH}`,
        ]);
      });

      await closeBranchesDropdown();

      await waitForBranchExceptions([
        { name: 'main', full_path: PROJECT_PATH },
        { name: 'release', full_path: OTHER_PROJECT_PATH },
      ]);
    });

    it('keeps the modal open on duplicated entries', async () => {
      await openModal();
      await typeEntries('main, main');
      findInModal('add-button').click();

      await waitForAssertion(() => {
        expect(getText(findInModal('duplicate-error'))).toBe('Please remove duplicated values');
      });
      expect(findModal()).not.toBe(null);
      expect(previewRule().branch_exceptions ?? []).toEqual([]);
    });

    it('leaves the list and the rule unchanged on cancel', async () => {
      await addBranches('main');
      await closeBranchesDropdown();
      await waitForBranchExceptions([{ name: 'main', full_path: PROJECT_PATH }]);

      await openModal();
      await typeEntries(`release@${OTHER_PROJECT_PATH}`);
      findInModal('cancel-button').click();

      await waitForAssertion(() => {
        expect(findModal()).toBe(null);
      });
      await openBranchesDropdown();
      expect(findListedBranches()).toEqual([`main ${PROJECT_PATH}`]);
      await closeBranchesDropdown();
      await waitForBranchExceptions([{ name: 'main', full_path: PROJECT_PATH }]);
    });

    it('removes a clicked branch from the rule', async () => {
      await addBranches(`main, release@${OTHER_PROJECT_PATH}`);
      await waitForAssertion(() => {
        expect(findListedBranches()).toHaveLength(2);
      });

      within(findBranchesMenu())
        .getAllByRole('option')
        .find((option) => getText(option).startsWith('release'))
        .click();
      await closeBranchesDropdown();

      await waitForBranchExceptions([{ name: 'main', full_path: PROJECT_PATH }]);
    });
  });

  describe('on a project, new approval policy', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policy: null, policyType: APPROVAL_POLICY_TYPE });
      await chooseExceptions();
    });

    it('offers and opens the protected branches modal', async () => {
      await openBranchesDropdown();

      expect(getText(findOpenBranchesFooterButton())).toBe('Add protected branches');

      findOpenBranchesFooterButton().click();

      await waitForAssertion(() => {
        expect(getText(findModalTitle())).toBe('Add protected branches');
      });
    });
  });
});
