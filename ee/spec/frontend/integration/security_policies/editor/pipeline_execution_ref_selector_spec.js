import { lastRequestVariables } from '@gitlab/frontend-tests/integration';
import getGroupProjects from 'test_fixtures/graphql/security_policies/integration/get_group_projects.query.graphql.json';
import commit from 'test_fixtures/security_policies/integration/ref_selector/commit.json';
import { PIPELINE_EXECUTION_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { refSelectorHandlers } from '../handlers';
import { server } from '../test_support/harness';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const CI_FILE_PATH = '.gitlab-ci.yml';

const [CI_PROJECT] = getGroupProjects.data.group.projects.nodes;

const findProjectToggle = () =>
  document.querySelector(
    '[data-testid="disabled-action"] [data-testid="pipeline-execution-project-dropdown"] button',
  );
const findProjectOption = () =>
  document.querySelector(`[data-testid="listbox-item-${CI_PROJECT.id}"]`);
const findFilePathInput = () => document.querySelector('#file-path');
const findRefSelector = () =>
  document.querySelector('[data-testid="pipeline-execution-ref-selector"]');
const findRefToggle = () =>
  findRefSelector()?.querySelector('[data-testid="base-dropdown-toggle"]') ?? null;
const findRefSearchInput = () =>
  findRefSelector()?.querySelector('.gl-listbox-search-input') ?? null;
const findRefOption = (value) =>
  findRefSelector()?.querySelector(`[data-testid="listbox-item-${value}"]`) ?? null;

const textWithoutBadges = (element) => {
  const clone = element.cloneNode(true);
  clone.querySelectorAll('.gl-badge').forEach((badge) => badge.remove());
  return getText(clone);
};

// Group header -> its options, each with its badges. Sorted, as only the default-first
// order is the ref selector's own.
const listedRefs = () =>
  Object.fromEntries(
    Array.from(findRefSelector().querySelectorAll('ul[role="group"]'), (group) => [
      textWithoutBadges(group.querySelector('[role="presentation"]')),
      Array.from(group.querySelectorAll('[role="option"]'), (option) => ({
        name: textWithoutBadges(option),
        badges: Array.from(option.querySelectorAll('.gl-badge'), getText),
      })).sort((a, b) => a.name.localeCompare(b.name)),
    ]),
  );

const searchRefs = (term) => waitAndSetValue(findRefSearchInput, term);

describe('Ref selector in the pipeline execution policy editor', () => {
  setupBeforeEach(async () => {
    server.use(...refSelectorHandlers());
    mountPolicyEditor({
      policy: null,
      policyType: PIPELINE_EXECUTION_POLICY_TYPE,
      fullPath: PROJECT_PATH,
    });

    await waitAndClick(findProjectToggle);
    await waitAndClick(findProjectOption);
    await waitForElement(findRefToggle);
  });

  it('reads "default branch" before a ref is picked', () => {
    expect(getText(findRefToggle())).toBe('default branch');
  });

  it('lists the branches with their default and protected badges, and the tags', async () => {
    findRefToggle().click();

    await waitForAssertion(() => {
      expect(listedRefs()).toEqual({
        Branches: [
          { name: 'feature', badges: [] },
          { name: 'master', badges: ['default'] },
          { name: 'stable', badges: ['protected'] },
        ],
        Tags: [{ name: 'v1.0.0', badges: [] }],
      });
    });
  });

  it('searches the branches, and looks the CI file up on the picked one', async () => {
    findRefToggle().click();
    await searchRefs('feat');

    await waitForAssertion(() => {
      expect(listedRefs()).toEqual({ Branches: [{ name: 'feature', badges: [] }] });
    });

    findRefOption('feature').click();
    await waitAndSetValue(findFilePathInput, CI_FILE_PATH);

    expect(getText(findRefToggle())).toBe('feature');
    await waitForAssertion(() => {
      expect(lastRequestVariables('getFile')).toEqual({
        fullPath: CI_PROJECT.fullPath,
        filePath: CI_FILE_PATH,
        ref: 'feature',
      });
    });
  });

  it('picks a tag', async () => {
    findRefToggle().click();
    await waitAndClick(() => findRefOption('v1.0.0'));

    await waitForAssertion(() => {
      expect(getText(findRefToggle())).toBe('v1.0.0');
    });
  });

  it('finds a commit by its short SHA, and shows the picked one truncated', async () => {
    findRefToggle().click();
    await searchRefs(commit.short_id);

    await waitForAssertion(() => {
      expect(listedRefs()).toEqual({ Commits: [{ name: commit.short_id, badges: [] }] });
    });

    findRefOption(commit.id).click();

    await waitForAssertion(() => {
      expect(getText(findRefToggle())).toBe(commit.id.slice(0, 8));
    });
  });
});
