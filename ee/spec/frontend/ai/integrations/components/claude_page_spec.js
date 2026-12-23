import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlBadge, GlButton, GlDisclosureDropdown, GlLoadingIcon, GlTab } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { visitUrl } from '~/lib/utils/url_utility';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import ClaudePage from 'ee/ai/integrations/components/claude_page.vue';
import ClaudeConfiguration from 'ee/ai/integrations/components/claude_configuration.vue';
import ClaudeDisableModal from 'ee/ai/integrations/components/claude_disable_modal.vue';
import ClaudeMemberAccess from 'ee/ai/integrations/components/member_access/claude_member_access.vue';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';
const SETUP_PATH = '/groups/my-group/-/automate/integrations/claude/setup';
const EDIT_PATH = '/groups/my-group/-/automate/integrations/claude/edit';
const INTEGRATIONS_PATH = '/groups/my-group/-/automate/integrations';

describe('ClaudePage', () => {
  let wrapper;
  let claudeIntegrationResolver;
  let settleIntegration;

  const createComponent = ({ canManage = true } = {}) => {
    claudeIntegrationResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleIntegration = { resolve, reject };
        }),
    );
    const { apolloProvider } = createControlledMockApollo([], {
      Query: { claudeIntegration: claudeIntegrationResolver },
    });

    wrapper = shallowMountExtended(ClaudePage, {
      apolloProvider,
      propsData: {
        groupFullPath: GROUP_PATH,
        canManage,
        setupPath: SETUP_PATH,
        editPath: EDIT_PATH,
        integrationsPath: INTEGRATIONS_PATH,
      },
      stubs: {
        PageHeading,
        GlTabs: stubComponent({}, { template: '<div><slot></slot></div>' }),
        GlTab: stubComponent(GlTab, { template: '<div><slot></slot></div>' }),
      },
    });
  };

  const resolveIntegration = async (integration) => {
    settleIntegration.resolve({
      __typename: 'ClaudeIntegration',
      id: GROUP_PATH,
      boundary: 'ALL',
      ...integration,
    });
    await waitForPromises();
  };

  const findBadge = () => wrapper.findComponent(GlBadge);
  const findEnableButton = () => wrapper.findComponent(GlButton);
  const findActions = () => wrapper.findComponent(GlDisclosureDropdown);
  const findHeadingActions = () => wrapper.findByTestId('page-heading-actions');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findLoadError = () => wrapper.findComponentByTestId('claude-page-load-error');
  const findLoadingIcons = () => wrapper.findAllComponents(GlLoadingIcon);
  const findMemberAccess = () => wrapper.findComponent(ClaudeMemberAccess);
  const findConfiguration = () => wrapper.findComponent(ClaudeConfiguration);
  const findTabs = () => wrapper.findAllComponents(GlTab);
  const findDisableModal = () => wrapper.findComponent(ClaudeDisableModal);
  const findItems = () =>
    findActions()
      .props('items')
      .map(({ text, href, variant }) => ({ text, href, variant }));
  const chooseToDisable = async () => {
    findActions().props('items').at(-1).action();
    await Vue.nextTick();
  };

  beforeEach(() => {
    createComponent();
  });

  it('asks for the state of the group', () => {
    expect(claudeIntegrationResolver).toHaveBeenCalledWith(
      {},
      { fullPath: GROUP_PATH },
      expect.anything(),
      expect.anything(),
    );
  });

  it('names the page once, beside a decorative logo', () => {
    expect(wrapper.findAll('h1')).toHaveLength(1);
    expect(wrapper.find('h1').text()).toBe('Claude');
    expect(wrapper.find('img').attributes('alt')).toBe('');
  });

  it('describes what the page is for', () => {
    expect(wrapper.findByTestId('page-heading-description').text()).toBe(
      'Review how Claude is set up and who is using it.',
    );
  });

  it('has a tab for the configuration and one for member access, without a count', () => {
    expect(
      findTabs().wrappers.map((tab) => [tab.props('title'), tab.props('queryParamValue')]),
    ).toEqual([
      ['Configuration', 'configuration'],
      ['Member access', 'connected-users'],
    ]);
    expect(findTabs().at(1).props('tabCount')).toBeNull();
  });

  it('loads the members only once their tab is opened', () => {
    expect(findTabs().at(0).props('lazy')).toBe(false);
    expect(findTabs().at(1).props('lazy')).toBe(true);
  });

  describe('while the state is loading', () => {
    it('shows a loading icon in place of the configuration', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findConfiguration().exists()).toBe(false);
    });

    it('shows a loading icon in place of the member access too', () => {
      expect(findLoadingIcons()).toHaveLength(2);
      expect(findMemberAccess().exists()).toBe(false);
    });

    it('shows no state and no way to act', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findHeadingActions().exists()).toBe(false);
    });
  });

  describe('when Claude is enabled', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: true, boundary: 'DENY' });
    });

    it('shows it as active', () => {
      expect(findBadge().text()).toBe('Active');
      expect(findBadge().props()).toMatchObject({ variant: 'success', icon: 'check-circle' });
    });

    it('links to the configuration form and offers to disable Claude from a named menu', () => {
      expect(findActions().props('toggleText')).toBe('More options for Claude');
      expect(findItems()).toEqual([
        { text: 'Edit configuration', href: EDIT_PATH },
        { text: 'Disable integration', variant: 'danger' },
      ]);
    });

    it('keeps the confirmation for this group closed', () => {
      expect(findDisableModal().props()).toEqual({ groupFullPath: GROUP_PATH, visible: false });
    });

    describe('and the Owner chooses to disable it', () => {
      beforeEach(async () => {
        await chooseToDisable();
      });

      it('asks for confirmation', () => {
        expect(findDisableModal().props('visible')).toBe(true);
        expect(visitUrl).not.toHaveBeenCalled();
      });

      it('closes the confirmation on dismissal, and stays on the page', async () => {
        findDisableModal().vm.$emit('change', false);
        await Vue.nextTick();

        expect(findDisableModal().props('visible')).toBe(false);
        expect(visitUrl).not.toHaveBeenCalled();
      });

      it('leaves for the integrations page once Claude is disabled, with the confirmation still open', async () => {
        findDisableModal().vm.$emit('disabled');
        await Vue.nextTick();

        expect(visitUrl).toHaveBeenCalledTimes(1);
        expect(visitUrl).toHaveBeenCalledWith(INTEGRATIONS_PATH);
        expect(findDisableModal().props('visible')).toBe(true);
      });
    });

    it('does not offer to enable it again', () => {
      expect(findEnableButton().exists()).toBe(false);
    });

    it('passes the state and the boundary to the configuration', () => {
      expect(findConfiguration().props()).toEqual({ enabled: true, boundary: 'DENY' });
      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('passes the group, the state and what the user may do to the member access', () => {
      expect(findMemberAccess().props()).toEqual({
        groupFullPath: GROUP_PATH,
        enabled: true,
        canManage: true,
        setupPath: SETUP_PATH,
      });
    });
  });

  describe('when Claude is not enabled', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: false });
    });

    it('shows it as inactive', () => {
      expect(findBadge().text()).toBe('Inactive');
      expect(findBadge().props()).toMatchObject({ variant: 'neutral', icon: null });
    });

    it('offers to enable it on the setup page, without a menu', () => {
      expect(findEnableButton().text()).toBe('Enable');
      expect(findEnableButton().attributes('href')).toBe(SETUP_PATH);
      expect(findActions().exists()).toBe(false);
    });

    it('tells the configuration that Claude is not enabled', () => {
      expect(findConfiguration().props('enabled')).toBe(false);
    });

    it('tells the member access that Claude is not enabled', () => {
      expect(findMemberAccess().props('enabled')).toBe(false);
    });
  });

  describe('when the group has no Claude integration yet', () => {
    beforeEach(async () => {
      settleIntegration.resolve(null);
      await waitForPromises();
    });

    it('shows no badge and offers to enable it', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findEnableButton().attributes('href')).toBe(SETUP_PATH);
      expect(findActions().exists()).toBe(false);
    });

    it('shows the configuration as not enabled, without a boundary', () => {
      expect(findConfiguration().props()).toEqual({ enabled: false, boundary: null });
    });
  });

  describe('when the boundary is not known', () => {
    beforeEach(async () => {
      await resolveIntegration({ enabled: true, boundary: null });
    });

    it('passes no boundary to the configuration', () => {
      expect(findConfiguration().props('boundary')).toBeNull();
    });
  });

  describe('when the state cannot be loaded', () => {
    beforeEach(async () => {
      settleIntegration.reject(new Error('Network error'));
      await waitForPromises();
    });

    it('says so above the tabs, so that it shows on either tab', () => {
      expect(findLoadError().element.compareDocumentPosition(findTabs().at(0).element)).toBe(
        Node.DOCUMENT_POSITION_FOLLOWING,
      );
    });

    it('says so with our own text and reports the error once', () => {
      expect(findLoadError().text()).toBe(
        'Could not load the Claude integration. Refresh the page to try again.',
      );
      expect(findLoadError().props('dismissible')).toBe(false);
      expect(wrapper.text()).not.toContain('Network error');
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });

    it('shows no state, no configuration and no way to act', () => {
      expect(findBadge().exists()).toBe(false);
      expect(findConfiguration().exists()).toBe(false);
      expect(findHeadingActions().exists()).toBe(false);
    });

    it('shows no member access and no loading icon', () => {
      expect(findMemberAccess().exists()).toBe(false);
      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('keeps both tabs', () => {
      expect(findTabs()).toHaveLength(2);
    });
  });

  describe('when the user cannot manage Claude', () => {
    beforeEach(() => {
      createComponent({ canManage: false });
    });

    describe('and Claude is enabled', () => {
      beforeEach(async () => {
        await resolveIntegration({ enabled: true });
      });

      it('shows the state and the configuration, with no way to act', () => {
        expect(findBadge().text()).toBe('Active');
        expect(findConfiguration().props('enabled')).toBe(true);
        expect(findHeadingActions().exists()).toBe(false);
      });

      it('has no confirmation to open', () => {
        expect(findDisableModal().exists()).toBe(false);
      });

      it('tells the member access that the user cannot manage', () => {
        expect(findMemberAccess().props('canManage')).toBe(false);
      });
    });

    describe('and Claude is not enabled', () => {
      beforeEach(async () => {
        await resolveIntegration({ enabled: false });
      });

      it('shows the state, with no way to enable it', () => {
        expect(findBadge().text()).toBe('Inactive');
        expect(findHeadingActions().exists()).toBe(false);
      });
    });
  });
});
