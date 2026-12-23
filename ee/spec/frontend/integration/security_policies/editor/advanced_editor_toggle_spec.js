import { SCAN_EXECUTION_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
// Loads the lazily imported editor and its Monaco graph at file load, so booting the split
// view does not transform it inside a hook on a cold CI runner.
import 'ee/security_orchestration/components/yaml_editor.vue';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { ignoreConsoleMessages, simulatePageReload } from '../test_support/harness';
import {
  resetSavedUserPreferences,
  savedPolicyAdvancedEditor,
} from '../test_support/user_preferences';
import { mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const findHeadingActions = () => document.querySelector('[data-testid="page-heading-actions"]');
// Read by role and `aria-checked`: the switch's label changes with its state.
const findSwitch = () => findHeadingActions()?.querySelector('[role="switch"]') ?? null;
const findFeedbackLink = () =>
  [...findHeadingActions().querySelectorAll('a')].find(
    (link) => getText(link) === 'Give us feedback',
  ) ?? null;
const findRuleEditor = () => document.querySelector('[data-testid="rule-editor"]');
const findSplitYamlEditor = () =>
  document.querySelector('[data-testid="yaml-section"] [data-testid="source-editor-container"]');
const findYamlPreview = () => document.querySelector('[data-testid="rule-editor-preview"]');
const findEditorModeButton = (text) => findButtonContainingText(text, document.body);

const mountEditor = (policyEditorEnabled) =>
  mountPolicyEditor({
    fullPath: PROJECT_PATH,
    policy: null,
    policyType: SCAN_EXECUTION_POLICY_TYPE,
    dataset: { policyEditorEnabled: String(policyEditorEnabled) },
  });

// Stands in for the toggle's production page reload, which jsdom cannot perform.
const toggleAndReload = async (expectedSavedValue, waitForEditor) => {
  await waitAndClick(findSwitch);

  await waitForAssertion(() => {
    expect(savedPolicyAdvancedEditor()).toBe(expectedSavedValue);
  });

  await simulatePageReload(() => mountEditor(savedPolicyAdvancedEditor()));
  await waitForElement(waitForEditor);
};

describe('Advanced editor toggle', () => {
  // The toggle reloads the page after a save; jsdom refuses and logs it.
  ignoreConsoleMessages([/Not implemented: navigation/]);

  describe('switching the advanced editor on', () => {
    setupBeforeEach(async () => {
      resetSavedUserPreferences();
      mountEditor(false);
      await waitForElement(findYamlPreview);

      await toggleAndReload(true, findSplitYamlEditor);
    });

    it('boots the advanced editor from the saved preference', () => {
      expect(findRuleEditor()).not.toBe(null);
      expect(findSplitYamlEditor()).not.toBe(null);
      expect(findEditorModeButton('Rule mode')).toBe(null);
      expect(findEditorModeButton('.yaml mode')).toBe(null);
      expect(findYamlPreview()).toBe(null);
      expect(findFeedbackLink()).not.toBe(null);
      expect(findSwitch().getAttribute('aria-checked')).toBe('true');
    });
  });

  describe('switching the advanced editor off', () => {
    setupBeforeEach(async () => {
      resetSavedUserPreferences();
      mountEditor(true);
      await waitForElement(findSplitYamlEditor);

      await toggleAndReload(false, findYamlPreview);
    });

    it('boots the standard editor from the saved preference', () => {
      expect(findEditorModeButton('Rule mode')).not.toBe(null);
      expect(findEditorModeButton('.yaml mode')).not.toBe(null);
      expect(getText(findYamlPreview())).toContain('.yaml preview');
      expect(findSplitYamlEditor()).toBe(null);
      expect(findFeedbackLink()).toBe(null);
      expect(findSwitch().getAttribute('aria-checked')).toBe('false');
    });
  });
});
