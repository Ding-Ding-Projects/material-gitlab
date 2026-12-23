import { parse } from 'yaml';
import { lastRequestVariables } from '@gitlab/frontend-tests/integration';
import projectRunnerTags from 'test_fixtures/graphql/security_policies/integration/get_project_runner_tags.query.graphql.json';
import groupRunnerTags from 'test_fixtures/graphql/security_policies/integration/get_group_runner_tags.query.graphql.json';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
  whenEnabled,
} from '../test_support/dom_helpers';
import { GROUP_PATH, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const distinctTags = ({ runners }) =>
  [...new Set(runners.nodes.flatMap(({ tagList }) => tagList))].sort();

// Recorded by ee/spec/frontend/fixtures/security_policies_integration.rb.
const RECORDED_TAGS = {
  [PROJECT_PATH]: distinctTags(projectRunnerTags.data.project),
  [GROUP_PATH]: distinctTags(groupRunnerTags.data.group),
};

const TAGS_OPERATION = {
  [PROJECT_PATH]: 'getProjectRunnerTags',
  [GROUP_PATH]: 'getGroupRunnerTags',
};

const SEARCH_TERM = 'mac';
const UNKNOWN_TAG = 'windows';

const SPECIFIC_TAG_MODE = 'has specific tag';
const NON_EXISTING_TAGS_MESSAGE =
  'Non-existing tags have been detected in the policy yaml. As a result, rule mode has been disabled. To enable rule mode, remove those non-existing tags from the policy yaml.';

// A pipeline rule on named branches matches no predefined strategy, so the editor opens in
// the custom configuration, where the action builder renders.
const policyWithTags = (tags) => ({
  name: 'Tagged secret detection',
  description: '',
  enabled: true,
  rules: [{ type: 'pipeline', branches: ['main'] }],
  actions: [{ scan: 'secret_detection', tags }],
});

const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
// The preview nests the policy under its type: `scan_execution_policy: [policy]`.
const previewPolicy = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy;
};

const findConfigRadio = (value) =>
  document.querySelector(`[data-testid="enforcement-selection"] input[value="${value}"]`);
const findActionSection = () => document.querySelector('[data-testid="disabled-action"]');
const findActionAlert = () => findActionSection()?.querySelector('.gl-alert') ?? null;
const findActionOverlay = () =>
  findActionSection()?.querySelector('[data-testid="disabled-section-overlay"]') ?? null;

const findTagsListboxes = () =>
  document.querySelectorAll('[data-testid="action-0"] #policy-tags .gl-new-dropdown');
const findModeListbox = () => findTagsListboxes()[0] ?? null;
const findTagsListbox = () => findTagsListboxes()[1] ?? null;
const findToggle = (listbox) => listbox?.querySelector('.gl-new-dropdown-toggle') ?? null;
const findTagItem = (tag) =>
  findTagsListbox()?.querySelector(`[data-testid="listbox-item-${tag}"]`) ?? null;
const findSearchInput = () =>
  findTagsListbox()?.querySelector('[data-testid="listbox-search-input"]') ?? null;

const listedTags = () =>
  [...(findTagsListbox()?.querySelectorAll('[data-testid^="listbox-item-"]') ?? [])]
    .map((item) => getText(item))
    .sort();
const toggleTags = () => getText(findToggle(findTagsListbox())).split(', ').sort();

const waitForListedTags = (tags) =>
  waitForAssertion(() => {
    expect(listedTags()).toEqual(tags);
  });

const waitForPreviewTags = (tags) =>
  waitForAssertion(() => {
    expect([...(previewPolicy().actions[0].tags ?? [])].sort()).toEqual(tags);
  });

const openTagsDropdown = async (fullPath) => {
  mountPolicyEditor({ policy: null, fullPath });
  await waitAndClick(() => findConfigRadio('custom'));

  await waitAndClick(() => findToggle(findModeListbox()));
  await waitAndClick(() =>
    findModeListbox()?.querySelector('[data-testid="listbox-item-specific_tag"]'),
  );

  await waitAndClick(whenEnabled(() => findToggle(findTagsListbox())));
  await waitForListedTags(RECORDED_TAGS[fullPath]);
};

describe.each([PROJECT_PATH, GROUP_PATH])('Scan execution action runner tags at %s', (fullPath) => {
  const recordedTags = RECORDED_TAGS[fullPath];

  describe('listing the runner tags', () => {
    setupBeforeEach(() => openTagsDropdown(fullPath));

    it('lists each tag the runners carry once', () => {
      expect(listedTags()).toEqual(recordedTags);
      expect(new Set(listedTags()).size).toBe(listedTags().length);
    });
  });

  describe('picking tags', () => {
    const pickedTags = recordedTags.slice(0, 2);

    setupBeforeEach(() => openTagsDropdown(fullPath));

    it('names the picked tags and writes them to the action', async () => {
      for (const tag of pickedTags) {
        // eslint-disable-next-line no-await-in-loop
        await waitAndClick(() => findTagItem(tag));
      }

      await waitForPreviewTags(pickedTags);
      expect(toggleTags()).toEqual(pickedTags);
    });
  });

  describe('searching the tags', () => {
    const searchedTags = recordedTags.filter((tag) => tag.includes(SEARCH_TERM));

    // The dropdown also filters loaded tags itself, so only the request proves the server search.
    setupBeforeEach(async () => {
      await openTagsDropdown(fullPath);
      await waitAndSetValue(findSearchInput, SEARCH_TERM);
      await waitForAssertion(() => {
        expect(lastRequestVariables(TAGS_OPERATION[fullPath])).toEqual({
          fullPath,
          tagList: SEARCH_TERM,
        });
      });
      await waitForListedTags(searchedTags);
    });

    it('searches the runners by tag, lists only the matching tags and writes the picked one', async () => {
      expect(searchedTags).toHaveLength(1);
      expect(listedTags()).toEqual(searchedTags);

      await waitAndClick(() => findTagItem(searchedTags[0]));

      await waitForPreviewTags(searchedTags);
    });
  });

  describe('editing a policy with a saved tag', () => {
    const [savedTag] = recordedTags;

    setupBeforeEach(async () => {
      mountPolicyEditor({ policy: policyWithTags([savedTag]), fullPath });
      await waitForAssertion(() => {
        expect(getText(findToggle(findTagsListbox()))).toBe(savedTag);
      });
    });

    it('shows the specific tag mode and the saved tag', () => {
      expect(getText(findToggle(findModeListbox()))).toBe(SPECIFIC_TAG_MODE);
      expect(getText(findToggle(findTagsListbox()))).toBe(savedTag);
      expect(findActionAlert()).toBe(null);
      expect(findActionOverlay()).toBe(null);
    });
  });

  describe('editing a policy with a tag no runner carries', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policy: policyWithTags([UNKNOWN_TAG]), fullPath });
      await waitForElement(findActionAlert);
    });

    it('asks the runners for the missing tag, then disables rule mode for the actions and says why', () => {
      expect(lastRequestVariables(TAGS_OPERATION[fullPath])).toEqual({
        fullPath,
        tagList: [UNKNOWN_TAG],
      });
      expect(recordedTags).not.toContain(UNKNOWN_TAG);
      expect(getText(findActionAlert())).toContain(NON_EXISTING_TAGS_MESSAGE);
      expect(findActionOverlay()).not.toBe(null);
    });
  });
});
