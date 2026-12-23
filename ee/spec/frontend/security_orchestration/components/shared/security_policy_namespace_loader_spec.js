import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { print } from 'graphql';
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import SecurityPolicyNamespaceLoader from 'ee/security_orchestration/components/shared/security_policy_namespace_loader.vue';
import securityPolicyNamespaceQuery from 'ee/security_orchestration/graphql/queries/security_policy_namespace.query.graphql';
import projectSecurityPolicyNamespaceQuery from 'ee/security_orchestration/graphql/queries/project_security_policy_namespace.query.graphql';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';

Vue.use(VueApollo);

const GROUP_PATH = 'gitlab-org';
const PROJECT_PATH = 'gitlab-org/gitlab';
const POLICY_PROJECT_PATH = 'gitlab-org/security-policy-project';

const LOAD_ERROR = 'Could not load the security policy project. Reload the page to try again.';

const policyProject = (overrides = {}) => ({
  __typename: 'Project',
  id: 'gid://gitlab/Project/19',
  name: 'Security policy project',
  fullPath: POLICY_PROJECT_PATH,
  webPath: `/${POLICY_PROJECT_PATH}`,
  repository: { __typename: 'Repository', rootRef: 'main' },
  ...overrides,
});

const namespaceResponse = ({
  typename = 'Group',
  securityPolicyProject = policyProject(),
  ...fields
} = {}) => ({
  data: {
    namespace: {
      __typename: typename,
      id: `gid://gitlab/${typename}/1`,
      ...fields,
      securityPolicyProject,
    },
  },
});

const groupResponse = ({ designatedAsCsp = false, ...options } = {}) =>
  namespaceResponse({ typename: 'Group', designatedAsCsp, ...options });
// The project document does not request `designatedAsCsp`: only groups can be the CSP.
const projectResponse = (options = {}) => namespaceResponse({ typename: 'Project', ...options });

const serverError = () => Object.assign(new Error('Internal Server Error'), { statusCode: 500 });

const EXPECTED_POLICY_PROJECT = {
  id: 'gid://gitlab/Project/19',
  name: 'Security policy project',
  fullPath: POLICY_PROJECT_PATH,
  branch: 'main',
  policyYamlPath: `/${POLICY_PROJECT_PATH}/-/blob/main/.gitlab/security-policies/policy.yml`,
};

// Reads the injected value in `data()`, as `policies/app.vue` and `editor_wrapper.vue` do,
// so the value has to be final before the app is created.
const TestApp = {
  name: 'TestApp',
  inject: {
    assignedPolicyProject: {},
    designatedAsCsp: { default: 'not provided' },
    namespacePath: {},
  },
  data() {
    return {
      projectAtCreation: this.assignedPolicyProject,
      designatedAsCspAtCreation: this.designatedAsCsp,
    };
  },
  render(h) {
    return h('div', { attrs: { 'data-testid': 'test-app' } }, [
      h('span', { attrs: { 'data-testid': 'assigned-policy-project' } }, [
        JSON.stringify(this.projectAtCreation),
      ]),
      h('span', { attrs: { 'data-testid': 'designated-as-csp' } }, [
        JSON.stringify(this.designatedAsCspAtCreation),
      ]),
      h('span', { attrs: { 'data-testid': 'namespace-path' } }, [this.namespacePath]),
    ]);
  },
};

describe('SecurityPolicyNamespaceLoader', () => {
  let wrapper;
  let groupHandler;
  let projectHandler;

  const createComponent = ({
    namespaceType = NAMESPACE_TYPES.GROUP,
    namespacePath = namespaceType === NAMESPACE_TYPES.GROUP ? GROUP_PATH : PROJECT_PATH,
    provide = {},
    groupQueryHandler = jest.fn().mockResolvedValue(groupResponse()),
    projectQueryHandler = jest.fn().mockResolvedValue(projectResponse()),
  } = {}) => {
    groupHandler = groupQueryHandler;
    projectHandler = projectQueryHandler;

    wrapper = mountExtended(SecurityPolicyNamespaceLoader, {
      apolloProvider: createMockApollo([
        [securityPolicyNamespaceQuery, groupHandler],
        [projectSecurityPolicyNamespaceQuery, projectHandler],
      ]),
      propsData: { app: TestApp },
      provide: { namespacePath, namespaceType, ...provide },
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findApp = () => wrapper.findComponent(TestApp);
  const providedPolicyProject = () =>
    JSON.parse(wrapper.findByTestId('assigned-policy-project').text());
  const providedDesignatedAsCsp = () =>
    JSON.parse(wrapper.findByTestId('designated-as-csp').text());

  describe('on a group page', () => {
    beforeEach(async () => {
      createComponent({ namespaceType: NAMESPACE_TYPES.GROUP });
      await waitForPromises();
    });

    it('requests the group document for the namespace path', () => {
      expect(groupHandler).toHaveBeenCalledWith({ fullPath: GROUP_PATH });
      expect(projectHandler).not.toHaveBeenCalled();
    });

    it('provides the policy project in the shape the components inject', () => {
      expect(providedPolicyProject()).toStrictEqual(EXPECTED_POLICY_PROJECT);
    });

    it('keeps the values provided above it available to the app', () => {
      expect(wrapper.findByTestId('namespace-path').text()).toBe(GROUP_PATH);
    });

    it('renders the app without the loading icon or the alert', () => {
      expect(findApp().exists()).toBe(true);
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('on a project page', () => {
    beforeEach(async () => {
      createComponent({ namespaceType: NAMESPACE_TYPES.PROJECT });
      await waitForPromises();
    });

    it('requests the project document for the namespace path', () => {
      expect(projectHandler).toHaveBeenCalledWith({ fullPath: PROJECT_PATH });
      expect(groupHandler).not.toHaveBeenCalled();
    });

    it('provides the policy project in the shape the components inject', () => {
      expect(providedPolicyProject()).toStrictEqual(EXPECTED_POLICY_PROJECT);
    });
  });

  describe.each([true, false])('on a group page whose group designatedAsCsp is %s', (csp) => {
    beforeEach(async () => {
      createComponent({
        namespaceType: NAMESPACE_TYPES.GROUP,
        groupQueryHandler: jest.fn().mockResolvedValue(groupResponse({ designatedAsCsp: csp })),
      });
      await waitForPromises();
    });

    it('provides designatedAsCsp from the group document', () => {
      expect(providedDesignatedAsCsp()).toBe(csp);
    });
  });

  describe('designatedAsCsp on a project page', () => {
    it('is not requested by the project document', () => {
      expect(print(securityPolicyNamespaceQuery)).toContain('designatedAsCsp');
      expect(print(projectSecurityPolicyNamespaceQuery)).not.toContain('designatedAsCsp');
    });

    it('is provided as false', async () => {
      createComponent({ namespaceType: NAMESPACE_TYPES.PROJECT });
      await waitForPromises();

      expect(providedDesignatedAsCsp()).toBe(false);
    });
  });

  describe('when the policy project repository is empty', () => {
    beforeEach(async () => {
      createComponent({
        groupQueryHandler: jest.fn().mockResolvedValue(
          groupResponse({
            securityPolicyProject: policyProject({
              repository: { __typename: 'Repository', rootRef: null },
            }),
          }),
        ),
      });
      await waitForPromises();
    });

    it('falls back to the main branch, as the backend does, and provides no policy.yml path', () => {
      expect(providedPolicyProject()).toStrictEqual({
        id: EXPECTED_POLICY_PROJECT.id,
        name: EXPECTED_POLICY_PROJECT.name,
        fullPath: EXPECTED_POLICY_PROJECT.fullPath,
        branch: 'main',
      });
    });
  });

  describe.each`
    namespaceType              | handlerKey
    ${NAMESPACE_TYPES.GROUP}   | ${'groupQueryHandler'}
    ${NAMESPACE_TYPES.PROJECT} | ${'projectQueryHandler'}
  `('without a policy project on a $namespaceType page', ({ namespaceType, handlerKey }) => {
    const response = namespaceType === NAMESPACE_TYPES.GROUP ? groupResponse : projectResponse;
    const nullProjectHandler = () =>
      jest.fn().mockResolvedValue(response({ securityPolicyProject: null }));

    it('provides an empty object to the editor', async () => {
      createComponent({ namespaceType, [handlerKey]: nullProjectHandler() });
      await waitForPromises();

      expect(providedPolicyProject()).toStrictEqual({});
    });

    it('provides only the policy.yml flags to the list', async () => {
      createComponent({
        namespaceType,
        [handlerKey]: nullProjectHandler(),
        provide: { policyYamlMissing: 'true', policyYamlHasSyntaxErrors: 'false' },
      });
      await waitForPromises();

      expect(providedPolicyProject()).toStrictEqual({
        policyYamlMissing: 'true',
        policyYamlHasSyntaxErrors: 'false',
      });
    });

    it('marks a linked project the user cannot read', async () => {
      createComponent({
        namespaceType,
        [handlerKey]: nullProjectHandler(),
        provide: { policyProjectLinked: true },
      });
      await waitForPromises();

      expect(providedPolicyProject()).toStrictEqual({ linkedButUnreadable: true });
    });
  });

  describe('with the policy.yml flags from the list', () => {
    beforeEach(async () => {
      createComponent({
        provide: { policyYamlMissing: 'false', policyYamlHasSyntaxErrors: 'true' },
      });
      await waitForPromises();
    });

    it('merges them into the provided policy project', () => {
      expect(providedPolicyProject()).toStrictEqual({
        ...EXPECTED_POLICY_PROJECT,
        policyYamlMissing: 'false',
        policyYamlHasSyntaxErrors: 'true',
      });
    });
  });

  describe('with a readable linked project', () => {
    it('does not mark it as unreadable', async () => {
      createComponent({ provide: { policyProjectLinked: true } });
      await waitForPromises();

      expect(providedPolicyProject()).toStrictEqual(EXPECTED_POLICY_PROJECT);
    });
  });

  describe('while the document loads', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a large loading icon and not the app', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findLoadingIcon().props('size')).toBe('lg');
      expect(findApp().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the request fails with a server error', () => {
    beforeEach(async () => {
      createComponent({ groupQueryHandler: jest.fn().mockRejectedValue(serverError()) });
      await waitForPromises();
    });

    it('retries twice, a second and then three seconds apart, without rendering the app', async () => {
      expect(groupHandler).toHaveBeenCalledTimes(1);

      jest.advanceTimersByTime(1000);
      await waitForPromises();
      expect(groupHandler).toHaveBeenCalledTimes(2);
      expect(findAlert().exists()).toBe(false);
      expect(findApp().exists()).toBe(false);

      jest.advanceTimersByTime(3000);
      await waitForPromises();
      expect(groupHandler).toHaveBeenCalledTimes(3);

      jest.runOnlyPendingTimers();
      await waitForPromises();
      expect(groupHandler).toHaveBeenCalledTimes(3);
    });

    describe('after the retries fail', () => {
      beforeEach(async () => {
        jest.advanceTimersByTime(1000);
        await waitForPromises();
        jest.advanceTimersByTime(3000);
        await waitForPromises();
      });

      it('renders the danger alert and not the app', () => {
        expect(findAlert().text()).toBe(LOAD_ERROR);
        expect(findAlert().props('variant')).toBe('danger');
        expect(findApp().exists()).toBe(false);
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });
  });

  describe('when the request fails once and then succeeds', () => {
    beforeEach(async () => {
      createComponent({
        groupQueryHandler: jest
          .fn()
          .mockRejectedValueOnce(serverError())
          .mockResolvedValue(groupResponse()),
      });
      await waitForPromises();
      jest.advanceTimersByTime(1000);
      await waitForPromises();
    });

    it('renders the app with the policy project from the retry', () => {
      expect(groupHandler).toHaveBeenCalledTimes(2);
      expect(findAlert().exists()).toBe(false);
      expect(providedPolicyProject()).toStrictEqual(EXPECTED_POLICY_PROJECT);
    });
  });

  describe('when the document returns a GraphQL error', () => {
    beforeEach(async () => {
      createComponent({
        groupQueryHandler: jest
          .fn()
          .mockResolvedValue({ errors: [{ message: 'Something failed' }] }),
      });
      await waitForPromises();
      jest.runOnlyPendingTimers();
      await waitForPromises();
    });

    it('renders the alert without retrying and does not render the app', () => {
      expect(groupHandler).toHaveBeenCalledTimes(1);
      expect(findAlert().text()).toBe(LOAD_ERROR);
      expect(findApp().exists()).toBe(false);
    });
  });
});
