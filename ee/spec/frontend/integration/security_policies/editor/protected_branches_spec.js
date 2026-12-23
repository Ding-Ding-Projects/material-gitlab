import { editor as monacoEditor } from 'monaco-editor';
import { APPROVAL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
// Loads the lazily imported editor and its Monaco graph at file load, as yaml_mode_spec.js
// does: transforming it inside the test blocks past the timeout on a cold CI runner.
import 'ee/security_orchestration/components/yaml_editor.vue';
import { EXISTING_APPROVAL_POLICY, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const UNPROTECTED_BRANCH = 'not-a-protected-branch';

// Spelled out rather than imported, so the assertion proves the wiring, not the constant.
const INVALID_BRANCHES_MESSAGE = `The following branches do not exist on this development project: ${UNPROTECTED_BRANCH}. Please review all protected branches to ensure the values are accurate before updating this policy.`;

// The dropdown has no testid of its own; its header is the one that names protected branches.
// A plain selector scan, not a text query, keeps the polled waits cheap on the large editor DOM.
const findDropdown = () =>
  [...document.querySelectorAll('[data-testid="listbox-header-text"]')]
    .find((header) => getText(header) === 'Select protected branches')
    ?.closest('.gl-new-dropdown') ?? null;
const findToggle = () =>
  findDropdown()?.querySelector('[data-testid="base-dropdown-toggle"]') ?? null;
const findSearchInput = () =>
  findDropdown()?.querySelector('input.gl-listbox-search-input') ?? null;
const findOptions = () => [...(findDropdown()?.querySelectorAll('[role="option"]') ?? [])];
const findOption = (name) => findOptions().find((option) => getText(option) === name) ?? null;
const optionTexts = () =>
  findOptions()
    .map((option) => getText(option))
    .sort();
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');

const mountEditor = (policy = EXISTING_APPROVAL_POLICY) =>
  mountPolicyEditor({ policy, policyType: APPROVAL_POLICY_TYPE, fullPath: PROJECT_PATH });

const openDropdown = async () => {
  mountEditor();
  await waitAndClick(findToggle);
  await waitForElement(() => findOption('release/*'));
};

describe('Merge request approval policy protected branches at project level', () => {
  describe('listing protected branches', () => {
    setupBeforeEach(openDropdown);

    it('lists every protected branch and names the selected one on the toggle', () => {
      expect(optionTexts()).toEqual(['master', 'release/*']);
      expect(getText(findToggle())).toBe('master');
    });
  });

  describe('searching protected branches', () => {
    // The search is debounced by 250ms, so the boot waits for its result: a test-phase wait
    // that spans the debounce is projected over the CI slow line.
    setupBeforeEach(async () => {
      await openDropdown();
      await waitAndSetValue(findSearchInput, 'release');
      await waitForAssertion(() => {
        expect(optionTexts()).toEqual(['release/*']);
      });
    });

    it('lists only the matching branch, and adds the picked wildcard to the toggle', async () => {
      expect(optionTexts()).toEqual(['release/*']);

      findOption('release/*').click();

      await waitForAssertion(() => {
        expect(getText(findToggle())).toBe('master, release/*');
      });
    });
  });

  describe('a rule naming an unprotected branch', () => {
    setupBeforeEach(async () => {
      const [rule, ...rules] = EXISTING_APPROVAL_POLICY.rules;

      mountEditor({
        ...EXISTING_APPROVAL_POLICY,
        rules: [{ ...rule, branches: ['master', 'release/*', UNPROTECTED_BRANCH] }, ...rules],
      });

      await waitAndClick(() => findButtonContainingText('.yaml mode', document.body));
      // The YAML editor is an async component, so its Monaco model signals it finished loading.
      await waitForAssertion(() => {
        expect(monacoEditor.getModels().length).toBeGreaterThan(0);
      });
    });

    it('names only the unprotected branch on the return to rule mode', async () => {
      findButtonContainingText('Rule mode', document.body).click();

      // Split from the alert wait: re-rendering rule mode and the branch lookups are distinct UI.
      await waitForElement(findToggle);
      const alert = await waitForElement(findErrorAlert);

      expect(getText(alert)).toContain(INVALID_BRANCHES_MESSAGE);
    });
  });
});
