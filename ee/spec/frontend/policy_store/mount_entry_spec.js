import createDefaultClient from '~/lib/graphql';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { typePolicies } from 'ee/policy_store/apollo';
import { mountPolicyStoreEntry } from 'ee/policy_store/mount_entry';

const GROUP = { id: 'gid://gitlab/Group/11', fullPath: 'flightjs' };

// Captures what the entry received, so the spec compares identities instead of copies.
let received;

const Entry = {
  name: 'StubEntry',
  inject: ['features', 'services', 'namespaceType', 'namespacePath'],
  created() {
    received = {
      defaultClient: this.$apollo.provider.defaultClient,
      features: this.features,
      services: this.services,
      namespaceType: this.namespaceType,
      namespacePath: this.namespacePath,
    };
  },
  template: '<div data-testid="entry"></div>',
};

describe('mountPolicyStoreEntry', () => {
  let el;
  let vm;
  let mountProps;

  const buildMountProps = () =>
    Object.freeze({
      context: Object.freeze({ resources: [GROUP], basePath: '/groups/flightjs/-/policy_store' }),
      clients: Object.freeze({ graphql: createDefaultClient() }),
      props: Object.freeze({ emptyListSvgPath: '/empty.svg' }),
      features: Object.freeze({ ai_agent_tool_call_policies: true }),
      preferences: Object.freeze({ locale: 'en', theme: 'light' }),
      services: Object.freeze({ reportError: jest.fn(), track: jest.fn() }),
    });

  beforeEach(() => {
    received = undefined;
    el = document.createElement('div');
    document.body.appendChild(el);
    mountProps = buildMountProps();
  });

  afterEach(() => {
    unmountVueApp(vm);
    document.body.innerHTML = '';
  });

  describe('with an element', () => {
    beforeEach(() => {
      vm = mountPolicyStoreEntry(el, mountProps, { name: 'StubRoot', component: Entry });
    });

    it('returns the root instance', () => {
      expect(vm).not.toBeNull();
      expect(document.querySelector('[data-testid="entry"]')).not.toBeNull();
    });

    it("mounts on a provider over the host's GraphQL client", () => {
      expect(received.defaultClient).toBe(mountProps.clients.graphql);
    });

    it("registers the policyStore merge on the host's client", () => {
      const { policies } = mountProps.clients.graphql.cache;

      expect(policies.getMergeFunction('Namespace', 'policyStore')).toBe(
        typePolicies.Namespace.fields.policyStore.merge,
      );
    });

    it('provides the same features and services objects it was given', () => {
      expect(received.features).toBe(mountProps.features);
      expect(received.services).toBe(mountProps.services);
    });

    it('renders the entry through the container', () => {
      expect(received).toMatchObject({ namespaceType: 'group', namespacePath: GROUP.fullPath });
    });
  });

  describe('without an element', () => {
    it('returns null and mounts nothing', () => {
      vm = mountPolicyStoreEntry(null, mountProps, { name: 'StubRoot', component: Entry });

      expect(vm).toBeNull();
      expect(received).toBeUndefined();
    });
  });
});
