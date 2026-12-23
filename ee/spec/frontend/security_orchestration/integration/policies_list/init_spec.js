import initPoliciesList from 'ee/security_orchestration/init_security_policies_list';
import { createCache } from '~/lib/graphql';
import SecurityPoliciesListApp from 'ee/security_orchestration/components/policies/app.vue';
import SecurityPolicyNamespaceLoader from 'ee/security_orchestration/components/shared/security_policy_namespace_loader.vue';
import * as initVueAppModule from '~/lib/utils/vue3compat/init_vue_app';
import setWindowLocation from 'helpers/set_window_location_helper';
import { TEST_HOST } from 'helpers/test_constants';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import { DEFAULT_PROVIDE } from './mocks';

const EMPTY_DIV = document.createElement('div');

const TEST_DATASET = {
  policyYamlMissing: 'true',
  policyYamlHasSyntaxErrors: 'false',
};

describe('Policies List', () => {
  let vm;
  let root;

  beforeEach(() => {
    // The namespace loader queries on mount: keep the request pending instead of sending it.
    jest.spyOn(window, 'fetch').mockReturnValue(new Promise(() => {}));
    window.gon.features = {};
    root = document.createElement('div');
    document.body.appendChild(root);

    setWindowLocation(`${TEST_HOST}/-/security/policies`);
  });

  afterEach(() => {
    if (vm) {
      vm.$destroy();
    }
    root.remove();
  });

  const createComponent = ({ data, type }) => {
    const el = document.createElement('div');
    Object.assign(el.dataset, { ...DEFAULT_PROVIDE, ...TEST_DATASET, ...data });
    root.appendChild(el);
    vm = initPoliciesList(el, type);
  };

  const createEmptyComponent = () => {
    vm = initPoliciesList(null, null);
  };

  describe('default states', () => {
    it('sets up project-level', () => {
      createComponent({
        data: { namespacePath: 'path/to/project' },
        type: NAMESPACE_TYPES.PROJECT,
      });
      expect(root).not.toStrictEqual(EMPTY_DIV);
    });

    it('sets up group-level', () => {
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
      expect(root).not.toStrictEqual(EMPTY_DIV);
    });
  });

  describe.each`
    flag         | expected
    ${true}      | ${true}
    ${false}     | ${false}
    ${undefined} | ${false}
  `('when the package version flag is $flag', ({ flag, expected }) => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      window.gon.features = { dependencyFirewallPackageVersion: flag };
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it(`provides dependencyFirewallPackageVersionEnabled as ${expected}`, () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ dependencyFirewallPackageVersionEnabled: expected }),
        }),
      );
    });
  });

  describe.each`
    flag         | expected
    ${true}      | ${true}
    ${false}     | ${false}
    ${undefined} | ${false}
  `('when the age rule flag is $flag', ({ flag, expected }) => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      window.gon.features = { dependencyFirewallAgeRule: flag };
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it(`provides dependencyFirewallAgeRuleEnabled as ${expected}`, () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ dependencyFirewallAgeRuleEnabled: expected }),
        }),
      );
    });
  });

  describe('Apollo cache', () => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it.each`
      typename                 | object
      ${'ScanExecutionPolicy'} | ${{ __typename: 'ScanExecutionPolicy', name: 'Scan', source: { __typename: 'ProjectSecurityPolicySource' } }}
      ${'SecurityPolicyType'}  | ${{ __typename: 'SecurityPolicyType', policyConfigurationId: '1', type: 'approval_policy', name: 'Policy' }}
    `('identifies $typename objects as a host cache does', ({ object }) => {
      const [{ apolloProvider }] = initVueAppModule.initVueApp.mock.calls[0];

      expect(apolloProvider.defaultClient.cache.identify(object)).toBe(
        createCache().identify(object),
      );
    });
  });

  describe('security policy project', () => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it('renders the list app through the namespace loader', () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          component: SecurityPolicyNamespaceLoader,
          props: { app: SecurityPoliciesListApp },
        }),
      );
    });

    it('provides the policy.yml flags for the loader and no policy project of its own', () => {
      const [[{ provide }]] = initVueAppModule.initVueApp.mock.calls;

      expect(provide).toMatchObject({
        policyYamlMissing: 'true',
        policyYamlHasSyntaxErrors: 'false',
      });
      expect(provide).not.toHaveProperty('assignedPolicyProject');
    });
  });

  describe.each`
    type                       | namespacePath           | rootNamespacePath
    ${NAMESPACE_TYPES.GROUP}   | ${'root-group'}         | ${'root-group'}
    ${NAMESPACE_TYPES.GROUP}   | ${'root-group/sub/sub'} | ${'root-group'}
    ${NAMESPACE_TYPES.PROJECT} | ${'root-group/project'} | ${'root-group'}
  `('on a $type page at $namespacePath', ({ type, namespacePath, rootNamespacePath }) => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      createComponent({ data: { namespacePath }, type });
    });

    it(`provides rootNamespacePath as ${rootNamespacePath}, the first path segment`, () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ rootNamespacePath }),
        }),
      );
    });

    it('leaves designatedAsCsp to the namespace loader', () => {
      const [[{ provide }]] = initVueAppModule.initVueApp.mock.calls;

      expect(provide).not.toHaveProperty('designatedAsCsp');
    });
  });

  describe('error states', () => {
    it('does not have an element', () => {
      createEmptyComponent();

      expect(root).toStrictEqual(EMPTY_DIV);
    });
  });
});
