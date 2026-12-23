import initPolicyEditorApp from 'ee/security_orchestration/init_policy_editor';
import * as initVueAppModule from '~/lib/utils/vue3compat/init_vue_app';
import App from 'ee/security_orchestration/components/policy_editor/app.vue';
import SecurityPolicyNamespaceLoader from 'ee/security_orchestration/components/shared/security_policy_namespace_loader.vue';
import setWindowLocation from 'helpers/set_window_location_helper';
import { TEST_HOST } from 'helpers/test_constants';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import { DEFAULT_PROVIDE } from './mocks/mocks';

const EMPTY_DIV = document.createElement('div');

const TEST_DATASET = {
  disableSecurityPolicyProject: 'false',
  globalGroupApproversEnabled: 'true',
  roleApproverTypes: '["developer", "maintainer", "owner"]',
  softwareLicenses: '["3dfx Glide License"]',
  timezones:
    '[{"identifier":"Etc/GMT+12","name":"International Date Line West","abbr":"-12","offset":-43200,"formatted_offset":"-12:00"}]',
};

describe('Policy Editor', () => {
  let vm;
  let root;

  beforeEach(() => {
    // The namespace loader queries on mount: keep the request pending instead of sending it.
    jest.spyOn(window, 'fetch').mockReturnValue(new Promise(() => {}));
    root = document.createElement('div');
    document.body.appendChild(root);

    setWindowLocation(`${TEST_HOST}/-/security/policies/new`);
  });

  afterEach(() => {
    if (vm) {
      vm.$destroy();
    }
    root.remove();
  });

  const createComponent = ({ data, type }) => {
    const el = document.createElement('div');
    // The server no longer renders these two: the loader reads `designatedAsCsp` from GraphQL,
    // and `init_policy_editor.js` derives `rootNamespacePath` from the namespace path.
    const { designatedAsCsp, rootNamespacePath, ...dataset } = DEFAULT_PROVIDE;
    Object.assign(el.dataset, { ...dataset, ...TEST_DATASET, ...data });
    root.appendChild(el);
    vm = initPolicyEditorApp(el, type);
  };

  const createEmptyComponent = () => {
    vm = initPolicyEditorApp(null, null);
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

  describe('security policy project', () => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it('renders the editor app through the namespace loader', () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          component: SecurityPolicyNamespaceLoader,
          props: { app: App },
        }),
      );
    });

    it('provides no policy project of its own', () => {
      const [[{ provide }]] = initVueAppModule.initVueApp.mock.calls;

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
