import { apolloProvider } from '~/packages_and_registries/settings/project/graphql/index';
import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  findToastMessages,
  getText,
  screen,
  setInputValue,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  whenEnabled,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  getDependencyProxyPackagesSettings,
  updateDependencyProxyPackagesSettings,
} from './fixture_variants';
import { PACKAGE_REGISTRY_SECTION_ID, mountProjectRegistrySettings } from './test_setup';

const findSection = () => screen.queryByTestId('dependency-proxy-settings');

describe('Project > Settings > Packages and registries > Dependency proxy for Packages', () => {
  let section;

  beforeEach(async () => {
    document.getElementById('gl-toaster')?.remove();
    await apolloProvider.defaultClient.cache.reset();
  });

  const mountSettings = () =>
    mountProjectRegistrySettings(
      { showDependencyProxySettings: 'true' },
      PACKAGE_REGISTRY_SECTION_ID,
    );

  const mountAndWaitForForm = async () => {
    mountSettings();
    section = await waitForElement(findSection);
    await waitForElement(() => within(section).queryByLabelText('URL'));
  };

  const clickSave = () =>
    waitAndClick(
      whenEnabled(() => within(section).queryByRole('button', { name: 'Save changes' })),
    );

  describe('with default settings', () => {
    setupBeforeEach(mountAndWaitForForm);

    it('shows the Dependency Proxy section', () => {
      expect(getText(section)).toContain('Dependency Proxy');
    });

    it('enables the dependency proxy and saves the Maven URL', async () => {
      within(section).getByLabelText('Enable Dependency Proxy').click();
      await setInputValue(within(section).getByLabelText('URL'), 'http://example.com');
      await clickSave();

      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Settings saved successfully.');
      });
      expect(lastRequestVariables('updateDependencyProxyPackagesSettings')).toMatchObject({
        input: {
          projectPath: 'registry-settings-fixtures/settings-project',
          enabled: true,
          mavenExternalRegistryUrl: 'http://example.com',
        },
      });
    });

    it('saves the complete form', async () => {
      within(section).getByLabelText('Enable Dependency Proxy').click();
      await setInputValue(within(section).getByLabelText('URL'), 'http://example.com');
      await setInputValue(within(section).getByLabelText('Username'), 'username');
      await setInputValue(within(section).getByLabelText('Password'), 'password');
      await clickSave();

      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Settings saved successfully.');
      });
      expect(lastRequestVariables('updateDependencyProxyPackagesSettings')).toMatchObject({
        input: {
          projectPath: 'registry-settings-fixtures/settings-project',
          enabled: true,
          mavenExternalRegistryUrl: 'http://example.com',
          mavenExternalRegistryUsername: 'username',
          mavenExternalRegistryPassword: 'password',
        },
      });
    });
  });

  describe('when the server rejects a username without a password', () => {
    setupBeforeEach(async () => {
      setQueryVariant(updateDependencyProxyPackagesSettings).passwordBlank();
      await mountAndWaitForForm();
    });

    it('shows the error from the server', async () => {
      within(section).getByLabelText('Enable Dependency Proxy').click();
      await setInputValue(within(section).getByLabelText('URL'), 'http://example.com');
      await setInputValue(within(section).getByLabelText('Username'), 'user1');
      await clickSave();

      await waitForAssertion(() => {
        expect(getText(section)).toContain("Maven external registry password can't be blank");
      });
      expect(findToastMessages()).not.toContain('Settings saved successfully.');
      expect(lastRequestVariables('updateDependencyProxyPackagesSettings')).toMatchObject({
        input: {
          enabled: true,
          mavenExternalRegistryUrl: 'http://example.com',
          mavenExternalRegistryUsername: 'user1',
          mavenExternalRegistryPassword: null,
        },
      });
    });
  });

  describe('with existing settings', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getDependencyProxyPackagesSettings).withSettings();
      await mountAndWaitForForm();
      await waitForAssertion(() => {
        expect(within(section).getByLabelText('Username').value).toBe('user');
      });
    });

    it('clears the username', async () => {
      await setInputValue(within(section).getByLabelText('Username'), '');
      await clickSave();

      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('Settings saved successfully.');
      });
      expect(lastRequestVariables('updateDependencyProxyPackagesSettings')).toMatchObject({
        input: {
          projectPath: 'registry-settings-fixtures/settings-project',
          mavenExternalRegistryUsername: '',
        },
      });
    });
  });

  describe('when showDependencyProxySettings is false', () => {
    setupBeforeEach(async () => {
      mountProjectRegistrySettings({}, PACKAGE_REGISTRY_SECTION_ID);
      await waitForElement(() =>
        screen.queryByTestId('project-packages-protection-rules-settings'),
      );
    });

    it('hides the Dependency Proxy section', () => {
      expect(findSection()).toBeNull();
    });
  });
});
