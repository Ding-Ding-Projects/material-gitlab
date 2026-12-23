import { markRaw } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import PolicyStoreContainer from 'ee/policy_store/components/policy_store_container.vue';

const GROUP = { id: 'gid://gitlab/Group/11', fullPath: 'flightjs' };
const PROJECT = { id: 'gid://gitlab/Project/22', fullPath: 'flightjs/Flight' };
const USER = { id: 'gid://gitlab/User/33', fullPath: 'someone' };
const BASE_PATH = '/groups/flightjs/-/security/policy_store';
const ORGANIZATION_ID = 1;

const INJECTED_KEYS = [
  'namespaceType',
  'namespacePath',
  'organizationId',
  'listPath',
  'emptyListSvgPath',
];

// Stands in for an entry app: it renders what it injected, so the spec reads the container's
// provide contract from the DOM.
const Entry = {
  name: 'StubEntry',
  inject: Object.fromEntries(INJECTED_KEYS.map((key) => [key, { default: 'not provided' }])),
  computed: {
    serialized() {
      return JSON.stringify(Object.fromEntries(INJECTED_KEYS.map((key) => [key, this[key]])));
    },
  },
  template: '<div data-testid="entry">{{ serialized }}</div>',
};

describe('PolicyStoreContainer', () => {
  let wrapper;
  let reportError;

  const createComponent = ({ resources = [], basePath = BASE_PATH, entryProps = {} } = {}) => {
    reportError = jest.fn();

    wrapper = mountExtended(PolicyStoreContainer, {
      propsData: { context: { resources, basePath }, entryProps, entry: markRaw(Entry) },
      provide: { services: { reportError, track: jest.fn() } },
    });
  };

  const findEntry = () => wrapper.findByTestId('entry');
  const injected = () => JSON.parse(findEntry().text());

  describe.each`
    description                                     | resources           | organizationId     | expected
    ${'a group page'}                               | ${[GROUP]}          | ${ORGANIZATION_ID} | ${{ namespaceType: 'group', namespacePath: GROUP.fullPath, organizationId: ORGANIZATION_ID, listPath: BASE_PATH }}
    ${'a project page'}                             | ${[GROUP, PROJECT]} | ${ORGANIZATION_ID} | ${{ namespaceType: 'project', namespacePath: PROJECT.fullPath, organizationId: ORGANIZATION_ID, listPath: '' }}
    ${'a project page in a user namespace (EC-3)'}  | ${[PROJECT]}        | ${ORGANIZATION_ID} | ${{ namespaceType: 'project', namespacePath: PROJECT.fullPath, organizationId: ORGANIZATION_ID, listPath: '' }}
    ${'an organization page'}                       | ${[]}               | ${ORGANIZATION_ID} | ${{ namespaceType: 'organization', namespacePath: '', organizationId: ORGANIZATION_ID, listPath: BASE_PATH }}
    ${'a group page that sends no organization id'} | ${[GROUP]}          | ${undefined}       | ${{ namespaceType: 'group', namespacePath: GROUP.fullPath, organizationId: '', listPath: BASE_PATH }}
  `('for $description', ({ resources, organizationId, expected }) => {
    beforeEach(() => {
      createComponent({ resources, entryProps: { organizationId } });
    });

    it('renders the entry with the derived container keys and reports no error', () => {
      expect(injected()).toMatchObject(expected);
      expect(reportError).not.toHaveBeenCalled();
    });
  });

  describe('with entry props', () => {
    it('provides each entry prop under its own name', () => {
      createComponent({
        resources: [GROUP],
        entryProps: { emptyListSvgPath: '/empty.svg' },
      });

      expect(injected().emptyListSvgPath).toBe('/empty.svg');
    });

    it('ignores entry props that collide with the derived keys', () => {
      createComponent({
        resources: [GROUP],
        entryProps: {
          namespaceType: 'organization',
          namespacePath: 'elsewhere',
          listPath: '/elsewhere',
        },
      });

      expect(injected()).toMatchObject({
        namespaceType: 'group',
        namespacePath: GROUP.fullPath,
        listPath: BASE_PATH,
      });
    });
  });

  describe.each`
    description                                          | resources
    ${'no resource and no organization id'}              | ${[]}
    ${'an innermost resource of another type and no id'} | ${[USER]}
  `('with $description (EC-1)', ({ resources }) => {
    beforeEach(() => {
      createComponent({ resources });
    });

    it('renders no entry and reports the wiring bug once', () => {
      expect(findEntry().exists()).toBe(false);
      expect(reportError).toHaveBeenCalledTimes(1);
      expect(reportError).toHaveBeenCalledWith(
        new Error('Policy store mounted without a container'),
      );
    });
  });
});
