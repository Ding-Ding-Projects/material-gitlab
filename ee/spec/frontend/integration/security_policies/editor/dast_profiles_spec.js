import { parse } from 'yaml';
import { within } from '@testing-library/vue';
import { setQueryVariant, snapshotRequests } from '@gitlab/frontend-tests/integration';
import dastScannerProfiles, {
  SECOND_SCANNER_PROFILE_NAME,
} from '../fixture_variants/dast_scanner_profiles';
import dastSiteProfiles, { SECOND_SITE_PROFILE_NAME } from '../fixture_variants/dast_site_profiles';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  whenEnabled,
} from '../test_support/dom_helpers';
import { ignoreConsoleMessages } from '../test_support/harness';
import { EXISTING_SCAN_EXECUTION_POLICY, mountPolicyEditor } from '../test_setup';

// The generated policy names the one recorded profile of each kind.
const [SAVED_DAST_ACTION] = EXISTING_SCAN_EXECUTION_POLICY.actions;

const DAST_PROFILES_ERROR =
  'Non-existing DAST profiles have been detected in the policy yaml. As a result, rule mode has been disabled. To enable rule mode, remove those non-existing profiles from the policy yaml.';

const SCANNER = {
  trigger: 'scanner-profile-trigger',
  placeholder: 'Select scanner profile',
  drawerTitle: 'Scanner profile library',
  savedName: SAVED_DAST_ACTION.scanner_profile,
  secondName: SECOND_SCANNER_PROFILE_NAME,
  policyKey: 'scanner_profile',
};

const SITE = {
  trigger: 'site-profile-trigger',
  placeholder: 'Select site profile',
  drawerTitle: 'Site profile library',
  savedName: SAVED_DAST_ACTION.site_profile,
  secondName: SECOND_SITE_PROFILE_NAME,
  policyKey: 'site_profile',
};

const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
const findConfigRadio = (value) =>
  document.querySelector(`[data-testid="enforcement-selection"] input[value="${value}"]`);
const findActionsSection = () => document.querySelector('[data-testid="disabled-action"]');
const findAction = () => document.querySelector('[data-testid="action-0"]');
const findInAction = (testId) => findAction()?.querySelector(`[data-testid="${testId}"]`) ?? null;
const findScanTypeSelector = () => findInAction('scan-type-selector');
// Loading profiles disables the triggers, and a disabled button ignores clicks.
const findEnabledTrigger = (testId) => whenEnabled(() => findInAction(testId));

const findDrawer = (title) => within(document.body).queryByText(title)?.closest('aside') ?? null;

// A profile entry is the closest ancestor of its name that also holds its `Select` button.
const findProfileEntry = (drawer, name) => {
  let element = within(drawer).queryByText(name);

  while (element && element !== drawer) {
    if (findButtonContainingText('Select', element)) return element;
    element = element.parentElement;
  }

  return null;
};

// The preview nests the policy under its type: `scan_execution_policy: [policy]`.
const previewDastAction = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy.actions[0];
};

const pick = async (findListbox, value) => {
  const listbox = await waitForElement(findListbox);
  listbox.querySelector('.gl-new-dropdown-toggle').click();
  await waitAndClick(() => listbox.querySelector(`[data-testid="listbox-item-${value}"]`));
};

const openDrawer = async (kind) => {
  await waitAndClick(findEnabledTrigger(kind.trigger));
  return waitForElement(() => findDrawer(kind.drawerTitle));
};

// The triggers are enabled before the profile queries start too, so wait for both requests.
const waitForProfilesToLoad = async () => {
  await waitForAssertion(() => {
    expect(snapshotRequests()).toMatchObject({
      DastScannerProfiles: expect.any(Number),
      DastSiteProfiles: expect.any(Number),
    });
  });
  await waitForElement(findEnabledTrigger(SCANNER.trigger));
  await waitForElement(findEnabledTrigger(SITE.trigger));
};

const useTwoProfilesOfEachKind = () => {
  setQueryVariant(dastScannerProfiles).twoProfiles();
  setQueryVariant(dastSiteProfiles).twoProfiles();
};

describe('DAST profiles in a project scan execution policy', () => {
  // The site profile summary injects a key only the on-demand scans app provides.
  ignoreConsoleMessages([/injection "additionalVariableOptions" not found/]);

  describe('on the create page with two profiles of each kind', () => {
    setupBeforeEach(async () => {
      useTwoProfilesOfEachKind();
      mountPolicyEditor({ policy: null });
      await waitAndClick(() => findConfigRadio('custom'));
      await pick(findScanTypeSelector, 'dast');
      await waitForProfilesToLoad();
    });

    it('asks the user to pick each profile', () => {
      expect(getText(findInAction(SCANNER.trigger))).toBe(SCANNER.placeholder);
      expect(getText(findInAction(SITE.trigger))).toBe(SITE.placeholder);
    });

    it.each([
      ['scanner', SCANNER],
      ['site', SITE],
    ])(
      'writes the %s profile picked in its library to the trigger and the policy',
      async (_, kind) => {
        const drawer = await openDrawer(kind);

        expect(findProfileEntry(drawer, kind.savedName)).not.toBe(null);

        const secondEntry = findProfileEntry(drawer, kind.secondName);
        expect(secondEntry).not.toBe(null);

        findButtonContainingText('Select', secondEntry).click();

        await waitForAssertion(() => {
          expect(getText(findInAction(kind.trigger))).toBe(kind.secondName);
          expect(previewDastAction()).toMatchObject({
            scan: 'dast',
            [kind.policyKey]: kind.secondName,
          });
        });
      },
    );
  });

  describe('on the edit page with two profiles of each kind', () => {
    setupBeforeEach(async () => {
      useTwoProfilesOfEachKind();
      mountPolicyEditor();
      await waitForProfilesToLoad();
    });

    it('shows the profiles the policy names on the triggers', async () => {
      await waitForAssertion(() => {
        expect(getText(findInAction(SCANNER.trigger))).toBe(SCANNER.savedName);
        expect(getText(findInAction(SITE.trigger))).toBe(SITE.savedName);
      });
    });

    it.each([
      ['scanner', SCANNER],
      ['site', SITE],
    ])('marks only the saved %s profile as in use', async (_, kind) => {
      const drawer = await openDrawer(kind);

      await waitForAssertion(() => {
        expect(getText(findProfileEntry(drawer, kind.savedName))).toContain('In use');
        expect(getText(findProfileEntry(drawer, kind.secondName))).not.toContain('In use');
      });
    });
  });

  // With a single profile of a kind the editor picks it over the saved name, so the error
  // only shows when the list holds more than one.
  describe.each([
    ['scanner', { scanner_profile: 'Deleted scanner profile' }],
    ['site', { site_profile: 'Deleted site profile' }],
  ])('on the edit page when the policy names a %s profile that does not exist', (_, missing) => {
    setupBeforeEach(async () => {
      useTwoProfilesOfEachKind();
      mountPolicyEditor({
        policy: {
          ...EXISTING_SCAN_EXECUTION_POLICY,
          actions: [{ ...SAVED_DAST_ACTION, ...missing }],
        },
      });
      await waitForElement(findActionsSection);
    });

    it('disables the actions section and says why', async () => {
      await waitForAssertion(() => {
        expect(getText(findActionsSection())).toContain(DAST_PROFILES_ERROR);
        expect(findActionsSection().querySelector('[inert]')).not.toBe(null);
      });
    });
  });
});
