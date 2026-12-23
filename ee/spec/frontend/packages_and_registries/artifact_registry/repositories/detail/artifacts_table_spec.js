import { GlDisclosureDropdown, GlDisclosureDropdownItem, GlLoadingIcon } from '@gitlab/ui';
import { RouterLinkStub } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import debianPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.debian.query.graphql.json';
import rpmPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.rpm.query.graphql.json';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { useFakeDate } from 'helpers/fake_date';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import {
  REPOSITORY_KIND_HOSTED,
  REPOSITORY_KIND_REMOTE,
} from 'ee/packages_and_registries/artifact_registry/constants';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import deleteArtifactMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/delete_artifact.mutation.graphql';
import ArtifactsTable from 'ee/packages_and_registries/artifact_registry/repositories/detail/artifacts_table.vue';
import DeleteArtifactModal from 'ee/packages_and_registries/artifact_registry/repositories/components/delete_artifact_modal.vue';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import {
  REMOTE_LAST_DOWNLOADED_AT,
  mockDeleteArtifactResponse,
  mockDeniedRepositoryPermissions,
  mockRepositoryPermissions,
  mockImagePage,
  mockMavenPackagePage,
  mockNpmPackagePage,
  mockRemoteImagePage,
  mockRemoteMavenPackagePage,
  mockRemoteNpmPackagePage,
  mockRepository,
} from '../../mock_data';

jest.mock('~/alert');

const debianPackageNodes =
  debianPackagesFixture.data.organization.artifactCentralRepository.packages.nodes;
const rpmPackageNodes =
  rpmPackagesFixture.data.organization.artifactCentralRepository.packages.nodes;

Vue.use(VueApollo);

describe('ArtifactRegistryArtifactsTable', () => {
  let wrapper;
  let deleteHandler;

  const mockToast = { show: jest.fn() };

  useFakeDate(2026, 6, 15);

  const findHeaders = () => wrapper.findAll('th').wrappers.map((th) => th.text());
  const findNameCells = () =>
    wrapper.findAllByTestId('artifact-name').wrappers.map((c) => c.text());
  const findVersionsCells = () =>
    wrapper.findAllByTestId('artifact-versions').wrappers.map((c) => c.text());
  const findNameRoutes = () =>
    wrapper.findAllComponents(RouterLinkStub).wrappers.map((link) => link.props('to'));
  const findDownloadTimes = () =>
    wrapper.findAllComponents(TimeAgoTooltip).wrappers.map((cell) => cell.props('time'));
  // Read off the row rather than off a test id, so a row that renders nothing at all in the
  // column is still comparable with one that renders a timestamp.
  const findLastDownloadedCells = () =>
    wrapper.findAll('tbody tr').wrappers.map((row) => {
      const cells = row.findAll('td').wrappers;

      return cells[cells.length - 2].text();
    });
  const findSortStates = () =>
    wrapper.findAllByRole('columnheader').wrappers.map((header) => header.attributes('aria-sort'));
  const findCopyButtons = () => wrapper.findAllComponents(ClipboardButton);
  const findRowMenus = () => wrapper.findAllComponents(GlDisclosureDropdown);
  const findRowItems = (row = 0) =>
    findRowMenus().at(row).findAllComponents(GlDisclosureDropdownItem);
  const findRowItemTexts = (row = 0) =>
    findRowItems(row).wrappers.map((item) => item.props('item').text);
  const findClearCacheItem = (row = 0) =>
    findRowMenus().at(row).findComponent('[data-testid="clear-cache"]');
  const findRowLoadingIcons = () =>
    findRowMenus().wrappers.map((menu) => menu.findComponent(GlLoadingIcon).exists());
  const findRowLoading = () => findRowMenus().wrappers.map((menu) => menu.props('loading'));
  const findOpenMenus = () =>
    findRowMenus().wrappers.map((menu) => menu.find('button').attributes('aria-expanded'));
  const openMenu = (row = 0) => findRowMenus().at(row).find('button').trigger('click');
  const findDeleteItem = (row = 0) =>
    findRowMenus().at(row).findComponent('[data-testid="delete-artifact"]');
  const findDeleteModal = () => wrapper.findComponent(DeleteArtifactModal);

  const createComponent = ({
    format = 'MAVEN',
    kind = REPOSITORY_KIND_HOSTED,
    artifacts = mockMavenPackagePage.nodes,
    name = mockRepository.name,
    permissions = mockRepositoryPermissions(),
    isLoading = false,
    provide = {},
  } = {}) => {
    deleteHandler = jest.fn().mockResolvedValue(mockDeleteArtifactResponse());

    const mockApollo = createMockApollo(
      [[deleteArtifactMutation, deleteHandler]],
      {},
      { typePolicies: { ...globalTypePolicies, ...typePolicies } },
    );

    wrapper = mountExtended(ArtifactsTable, {
      apolloProvider: mockApollo,
      propsData: { format, kind, artifacts, name, permissions, isLoading },
      provide,
      stubs: { RouterLink: RouterLinkStub, DeleteArtifactModal: true },
      mocks: { $toast: mockToast },
    });
  };

  const findDeleteAccepted = () => wrapper.emitted('delete-accepted');

  const chooseItem = async (item) => {
    item.props('item').action();
    await waitForPromises();
  };

  describe('the columns a hosted repository’s format calls for', () => {
    it.each([
      ['DOCKER', ['Image', 'Actions'], mockImagePage.nodes],
      ['OCI', ['Image', 'Actions'], mockImagePage.nodes],
      [
        'GO',
        ['Package', 'Actions'],
        [
          {
            __typename: 'ArtifactCentralGoPackage',
            id: 'go-1',
            path: 'gitlab.example.com/group/module',
          },
        ],
      ],
      ['MAVEN', ['Package', 'Actions'], mockMavenPackagePage.nodes],
      ['NPM', ['Package', 'Versions', 'Actions'], mockNpmPackagePage.nodes],
      ['DEBIAN', ['Package', 'Versions', 'Actions'], debianPackageNodes],
      ['RPM', ['Package', 'Versions', 'Actions'], rpmPackageNodes],
    ])('gives a %s repository exactly %j', (format, headers, artifacts) => {
      createComponent({ format, artifacts });

      expect(findHeaders()).toEqual(headers);
    });
  });

  describe('the columns a remote repository’s format calls for', () => {
    it.each([
      ['DOCKER', ['Image', 'Last downloaded', 'Actions'], mockRemoteImagePage.nodes],
      ['OCI', ['Image', 'Last downloaded', 'Actions'], mockRemoteImagePage.nodes],
      ['MAVEN', ['Package', 'Last downloaded', 'Actions'], mockRemoteMavenPackagePage.nodes],
      ['NPM', ['Package', 'Last downloaded', 'Actions'], mockRemoteNpmPackagePage.nodes],
    ])('gives a %s repository exactly %j', (format, headers, artifacts) => {
      createComponent({ format, kind: REPOSITORY_KIND_REMOTE, artifacts });

      expect(findHeaders()).toEqual(headers);
    });
  });

  describe('how a row is named', () => {
    it('names a container image outright', () => {
      createComponent({ format: 'DOCKER', artifacts: mockImagePage.nodes });

      expect(findNameCells()).toEqual(['payment-service', 'api-gateway']);
    });

    it('joins Maven coordinates with a colon', () => {
      createComponent({ format: 'MAVEN', artifacts: mockMavenPackagePage.nodes });

      expect(findNameCells()).toEqual(['com.company.payment:core']);
    });

    it('uses the Go module path outright', () => {
      createComponent({
        format: 'GO',
        artifacts: [
          {
            __typename: 'ArtifactCentralGoPackage',
            id: 'go-1',
            path: 'gitlab.example.com/group/module',
          },
        ],
      });

      expect(findNameCells()).toEqual(['gitlab.example.com/group/module']);
    });

    it('puts a scoped npm package behind its scope and leaves an unscoped one bare', () => {
      createComponent({ format: 'NPM', artifacts: mockNpmPackagePage.nodes });

      expect(findNameCells()).toEqual(['@company/payment-core', 'design-tokens']);
    });

    it.each([
      ['DEBIAN', debianPackageNodes, ['payment-agent', 'payment-cli']],
      ['RPM', rpmPackageNodes, ['payment-core', 'payment-api']],
    ])('uses the %s package name outright', (format, artifacts, names) => {
      createComponent({ format, artifacts });

      expect(findNameCells()).toEqual(names);
    });
  });

  it.each([
    ['NPM', mockNpmPackagePage.nodes, ['5', '12']],
    ['DEBIAN', debianPackageNodes, ['4', '1']],
    ['RPM', rpmPackageNodes, ['3', '1']],
  ])('renders the version count a %s repository reports', (format, artifacts, counts) => {
    createComponent({ format, artifacts });

    expect(findVersionsCells()).toEqual(counts);
  });

  describe('the Last downloaded column a remote repository carries', () => {
    // Nothing has pulled the cached copy, so the cell says nothing rather than dating the
    // download to the epoch.
    it('dates a downloaded artifact and leaves a never-downloaded one blank', () => {
      createComponent({
        format: 'DOCKER',
        kind: REPOSITORY_KIND_REMOTE,
        artifacts: mockRemoteImagePage.nodes,
      });

      expect(findDownloadTimes()).toEqual([REMOTE_LAST_DOWNLOADED_AT]);
      expect(findLastDownloadedCells()[1]).toBe('');
    });
  });

  describe('where a row leads', () => {
    it.each([
      ['DOCKER', mockImagePage.nodes],
      ['OCI', mockImagePage.nodes],
      ['MAVEN', mockMavenPackagePage.nodes],
      ['NPM', mockNpmPackagePage.nodes],
    ])('links every hosted %s row to that artifact version list', (format, artifacts) => {
      createComponent({ format, artifacts, name: 'a-repository' });

      expect(findNameRoutes()).toEqual(
        artifacts.map(({ id }) => ({
          name: 'artifact_versions',
          params: { id: 'a-repository', artifactId: id },
        })),
      );
    });

    it('addresses the artifact by id, never by the name the row renders', () => {
      createComponent({ format: 'MAVEN', artifacts: mockMavenPackagePage.nodes });

      expect(findNameCells()).toEqual(['com.company.payment:core']);
      expect(findNameRoutes()[0].params.artifactId).toBe(mockMavenPackagePage.nodes[0].id);
    });

    // Permanently, not until a later slice: the version list a row would open is served for a
    // hosted repository alone, so a remote row is terminal.
    it.each([
      ['DOCKER', mockRemoteImagePage.nodes],
      ['OCI', mockRemoteImagePage.nodes],
      ['MAVEN', mockRemoteMavenPackagePage.nodes],
      ['NPM', mockRemoteNpmPackagePage.nodes],
    ])('names every remote %s row without linking it', (format, artifacts) => {
      createComponent({ format, kind: REPOSITORY_KIND_REMOTE, artifacts });

      expect(findNameRoutes()).toEqual([]);
      expect(findNameCells()).toHaveLength(artifacts.length);
    });
  });

  // Artifact Registry sorts these rows by name and offers no other column, so the headers carry
  // no sort state for a reader to act on.
  it.each([
    ['hosted', REPOSITORY_KIND_HOSTED, mockNpmPackagePage.nodes],
    ['remote', REPOSITORY_KIND_REMOTE, mockRemoteNpmPackagePage.nodes],
  ])('offers no sort control on a %s table', (_label, kind, artifacts) => {
    createComponent({ format: 'NPM', kind, artifacts });

    expect(findSortStates()).toEqual([undefined, undefined, undefined]);
  });

  it.each([REPOSITORY_KIND_HOSTED, REPOSITORY_KIND_REMOTE])(
    'renders no columns for an unknown format on a %s repository',
    (kind) => {
      createComponent({ format: 'CONDA', kind, artifacts: [] });

      expect(findHeaders()).toEqual([]);
    },
  );

  describe('while the list is refetched', () => {
    beforeEach(() => createComponent({ isLoading: true }));

    it('marks the table busy and shows a loading icon in place of the rows', () => {
      expect(wrapper.find('table').attributes('aria-busy')).toBe('true');
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
      expect(findNameCells()).toEqual([]);
    });
  });

  describe('the copy name action', () => {
    it.each`
      format      | artifacts                     | title                  | names
      ${'DOCKER'} | ${mockImagePage.nodes}        | ${'Copy image name'}   | ${['payment-service', 'api-gateway']}
      ${'OCI'}    | ${mockImagePage.nodes}        | ${'Copy image name'}   | ${['payment-service', 'api-gateway']}
      ${'MAVEN'}  | ${mockMavenPackagePage.nodes} | ${'Copy package name'} | ${['com.company.payment:core']}
      ${'NPM'}    | ${mockNpmPackagePage.nodes}   | ${'Copy package name'} | ${['@company/payment-core', 'design-tokens']}
    `(
      'copies each $format row’s rendered name, naming the family it copies',
      ({ format, artifacts, title, names }) => {
        createComponent({ format, artifacts });

        expect(findCopyButtons().wrappers.map((button) => button.props('text'))).toEqual(names);
        expect(findCopyButtons().wrappers.map((button) => button.props('title'))).toEqual(
          names.map(() => title),
        );
      },
    );

    it('offers it on a remote row too', () => {
      createComponent({
        format: 'MAVEN',
        kind: REPOSITORY_KIND_REMOTE,
        artifacts: mockRemoteMavenPackagePage.nodes,
      });

      expect(findCopyButtons().wrappers.map((button) => button.props('text'))).toEqual([
        'com.company.payment:core',
      ]);
    });

    describe('when the delete verdict denies', () => {
      beforeEach(() => {
        createComponent({
          format: 'DOCKER',
          artifacts: mockImagePage.nodes,
          permissions: mockDeniedRepositoryPermissions(),
        });
      });

      it('stays on every row, since copying is a read', () => {
        expect(findCopyButtons()).toHaveLength(2);
        expect(findRowMenus()).toHaveLength(0);
      });
    });
  });

  describe('the row actions menu', () => {
    it('renders one per row, as an icon-only tertiary toggle naming the row', () => {
      createComponent({ format: 'DOCKER', artifacts: mockImagePage.nodes });

      expect(findRowMenus()).toHaveLength(2);
      expect(findRowMenus().at(0).props()).toMatchObject({
        icon: 'ellipsis_v',
        toggleText: 'More actions for payment-service',
        textSrOnly: true,
        category: 'tertiary',
        noCaret: true,
        placement: 'bottom-end',
      });
    });

    it('names a Maven row by its coordinates', () => {
      createComponent({ format: 'MAVEN', artifacts: mockMavenPackagePage.nodes });

      expect(findRowMenus().at(0).props('toggleText')).toBe(
        'More actions for com.company.payment:core',
      );
    });

    describe('on a remote row', () => {
      beforeEach(() => {
        createComponent({
          format: 'DOCKER',
          kind: REPOSITORY_KIND_REMOTE,
          artifacts: mockRemoteImagePage.nodes,
        });
      });

      it('offers Clear cache alone', () => {
        expect(findRowItemTexts()).toEqual(['Clear cache']);
        expect(findDeleteItem().exists()).toBe(false);
      });

      it('marks Clear cache destructive', () => {
        expect(findClearCacheItem().props('item')).toEqual({
          text: 'Clear cache',
          variant: 'danger',
          action: expect.any(Function),
        });
      });

      it('renders no confirmation', () => {
        expect(findDeleteModal().exists()).toBe(false);
      });
    });

    describe('on a hosted row', () => {
      it.each([
        ['DOCKER', mockImagePage.nodes, 'Delete image'],
        ['OCI', mockImagePage.nodes, 'Delete image'],
        ['MAVEN', mockMavenPackagePage.nodes, 'Delete package'],
        ['NPM', mockNpmPackagePage.nodes, 'Delete package'],
      ])('offers a destructive delete alone on a %s row', (format, artifacts, text) => {
        createComponent({ format, artifacts });

        expect(findRowItemTexts()).toEqual([text]);
        expect(findClearCacheItem().exists()).toBe(false);
        expect(findDeleteItem().props('item')).toEqual({
          text,
          variant: 'danger',
          action: expect.any(Function),
        });
      });
    });
  });

  describe('the delete verdict', () => {
    describe('when every other verdict denies', () => {
      beforeEach(() => {
        createComponent({
          format: 'DOCKER',
          artifacts: mockImagePage.nodes,
          permissions: mockDeniedRepositoryPermissions({ deleteArtifact: true }),
        });
      });

      it('renders a row menu on every row', () => {
        expect(findRowMenus()).toHaveLength(2);
      });
    });

    describe('when it denies on a hosted repository', () => {
      it.each([
        ['DOCKER', mockImagePage.nodes],
        ['OCI', mockImagePage.nodes],
        ['MAVEN', mockMavenPackagePage.nodes],
        ['NPM', mockNpmPackagePage.nodes],
      ])(
        'renders no row menu on a %s row, since the delete was its only item',
        (format, artifacts) => {
          createComponent({ format, artifacts, permissions: mockDeniedRepositoryPermissions() });

          expect(findRowMenus()).toHaveLength(0);
        },
      );

      it('keeps the rows themselves', () => {
        createComponent({
          format: 'DOCKER',
          artifacts: mockImagePage.nodes,
          permissions: mockDeniedRepositoryPermissions(),
        });

        expect(findNameCells()).toEqual(['payment-service', 'api-gateway']);
      });
    });

    describe('when it denies on a remote repository', () => {
      beforeEach(() => {
        createComponent({
          format: 'DOCKER',
          kind: REPOSITORY_KIND_REMOTE,
          artifacts: mockRemoteImagePage.nodes,
          permissions: mockDeniedRepositoryPermissions(),
        });
      });

      it('renders no row menu, since Clear cache was its only item', () => {
        expect(findRowMenus()).toHaveLength(0);
      });

      it('keeps the rows themselves', () => {
        expect(findNameCells()).toEqual(['payment-service', 'api-gateway']);
      });
    });

    describe('when it denies the delete alone', () => {
      it('renders no row menu', () => {
        createComponent({
          format: 'DOCKER',
          artifacts: mockImagePage.nodes,
          permissions: mockRepositoryPermissions({ deleteArtifact: false }),
        });

        expect(findRowMenus()).toHaveLength(0);
      });
    });

    describe('when it allows but the registry is suspended', () => {
      it.each([
        ['hosted', REPOSITORY_KIND_HOSTED, mockImagePage.nodes],
        ['remote', REPOSITORY_KIND_REMOTE, mockRemoteImagePage.nodes],
      ])(
        'renders no row menu on a %s repository, and keeps the rows',
        (_label, kind, artifacts) => {
          createComponent({
            format: 'DOCKER',
            kind,
            artifacts,
            provide: { isRegistryReadOnly: true, isRegistryDeleteBlocked: true },
          });

          expect(findRowMenus()).toHaveLength(0);
          expect(findNameCells()).toHaveLength(2);
        },
      );
    });

    describe('when it allows and the registry is read-only but serves deletes', () => {
      it.each`
        label       | kind                      | artifacts                    | testId
        ${'hosted'} | ${REPOSITORY_KIND_HOSTED} | ${mockImagePage.nodes}       | ${'delete-artifact'}
        ${'remote'} | ${REPOSITORY_KIND_REMOTE} | ${mockRemoteImagePage.nodes} | ${'clear-cache'}
      `('keeps the row menus on a $label repository', ({ kind, artifacts, testId }) => {
        createComponent({
          format: 'DOCKER',
          kind,
          artifacts,
          provide: { isRegistryReadOnly: true },
        });

        expect(findRowMenus()).toHaveLength(2);
        expect(wrapper.findAllByTestId(testId)).toHaveLength(2);
      });
    });

    describe('before the verdicts resolve', () => {
      it.each([
        ['hosted', REPOSITORY_KIND_HOSTED, mockImagePage.nodes],
        ['remote', REPOSITORY_KIND_REMOTE, mockRemoteImagePage.nodes],
      ])('renders no row menu on a %s repository', (_label, kind, artifacts) => {
        createComponent({ format: 'DOCKER', kind, artifacts, permissions: null });

        expect(findRowMenus()).toHaveLength(0);
        expect(findNameCells()).toHaveLength(2);
      });
    });
  });

  describe('clearing a remote cache entry', () => {
    const remoteImages = () =>
      createComponent({
        format: 'DOCKER',
        kind: REPOSITORY_KIND_REMOTE,
        artifacts: mockRemoteImagePage.nodes,
      });

    describe('when the mutation resolves', () => {
      beforeEach(async () => {
        remoteImages();
        await chooseItem(findClearCacheItem(1));
      });

      it('issues the mutation once, addressing that row by id within the repository', () => {
        expect(deleteHandler).toHaveBeenCalledTimes(1);
        expect(deleteHandler).toHaveBeenCalledWith({
          input: { name: mockRepository.name, id: mockRemoteImagePage.nodes[1].id },
        });
      });

      it('reports the deletion as scheduled through the toast, with no count', () => {
        expect(mockToast.show).toHaveBeenCalledTimes(1);
        expect(mockToast.show).toHaveBeenCalledWith(
          'Cache entry successfully scheduled for deletion.',
        );
      });

      it('reports the accepted delete once, so the page refreshes its list', () => {
        expect(findDeleteAccepted()).toHaveLength(1);
      });

      it('raises no alert', () => {
        expect(createAlert).not.toHaveBeenCalled();
      });
    });

    describe('while a request for the row is pending', () => {
      let resolveDelete;

      beforeEach(async () => {
        remoteImages();
        deleteHandler.mockReturnValue(
          new Promise((resolve) => {
            resolveDelete = resolve;
          }),
        );

        await openMenu();
        await findClearCacheItem().find('button').trigger('click');
        await findClearCacheItem().find('button').trigger('click');
        await waitForPromises();
      });

      it('drops a second request for the same row', () => {
        expect(deleteHandler).toHaveBeenCalledTimes(1);
      });

      it('shows a loading icon inside that row item alone', () => {
        expect(findRowLoadingIcons()).toEqual([true, false]);
      });

      it('leaves every toggle out of the loading state', () => {
        expect(findRowLoading()).toEqual([false, false]);
      });

      it('keeps the row menu open', () => {
        expect(findOpenMenus()).toEqual(['true', 'false']);
      });

      it('keeps the loading icon and the open menu until the request ends', async () => {
        const closeAndFocus = jest.spyOn(findRowMenus().at(0).vm, 'closeAndFocus');
        resolveDelete(mockDeleteArtifactResponse());
        await nextTick();

        expect(findRowLoadingIcons()).toEqual([true, false]);
        expect(findOpenMenus()).toEqual(['true', 'false']);
        expect(closeAndFocus).not.toHaveBeenCalled();

        await waitForPromises();

        expect(closeAndFocus).toHaveBeenCalledTimes(1);
        expect(findRowLoadingIcons()).toEqual([false, false]);
        expect(findOpenMenus()).toEqual(['false', 'false']);
      });

      it('still sends a request for another row', async () => {
        await chooseItem(findClearCacheItem(1));

        expect(deleteHandler).toHaveBeenCalledTimes(2);
      });

      it('accepts a new request once the first has settled', async () => {
        resolveDelete(mockDeleteArtifactResponse());
        await waitForPromises();
        await chooseItem(findClearCacheItem());

        expect(deleteHandler).toHaveBeenCalledTimes(2);
      });
    });

    describe('when the row is gone by the time the request ends', () => {
      let cleared;

      beforeEach(async () => {
        let resolveDelete;
        remoteImages();
        deleteHandler.mockReturnValue(
          new Promise((resolve) => {
            resolveDelete = resolve;
          }),
        );
        cleared = findClearCacheItem().props('item').action();
        await wrapper.setProps({ artifacts: mockRemoteImagePage.nodes.slice(1) });
        resolveDelete(mockDeleteArtifactResponse());
      });

      it('settles', async () => {
        await expect(cleared).resolves.toBeUndefined();

        expect(findRowMenus()).toHaveLength(1);
      });
    });

    describe('when the refetch drops the row', () => {
      let resolveDelete;
      let openMenusBefore;

      beforeEach(async () => {
        remoteImages();
        deleteHandler.mockReturnValue(
          new Promise((resolve) => {
            resolveDelete = resolve;
          }),
        );
        await openMenu();
        await findClearCacheItem().find('button').trigger('click');
        openMenusBefore = findOpenMenus();
        await wrapper.setProps({ artifacts: mockRemoteImagePage.nodes.slice(1) });
        resolveDelete(mockDeleteArtifactResponse());
        await waitForPromises();
      });

      it('leaves no row menu open', () => {
        expect(openMenusBefore).toEqual(['true', 'false']);

        expect(findOpenMenus()).toEqual(['false']);
      });
    });

    describe('when the payload carries errors', () => {
      beforeEach(async () => {
        remoteImages();
        deleteHandler.mockResolvedValue(
          mockDeleteArtifactResponse({ errors: ['Artifact not found.'] }),
        );
        await chooseItem(findClearCacheItem());
      });

      it('surfaces the error and shows no success toast', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Artifact not found.' });
        expect(mockToast.show).not.toHaveBeenCalled();
      });

      it('reports no accepted delete, because nothing was deleted', () => {
        expect(findDeleteAccepted()).toBeUndefined();
      });
    });

    describe('when the mutation fails outright', () => {
      beforeEach(async () => {
        remoteImages();
        deleteHandler.mockRejectedValue(new Error('Artifact Registry is down'));
        await openMenu();
        await findClearCacheItem().find('button').trigger('click');
        await waitForPromises();
      });

      it('closes the row menu and drops the loading icon', () => {
        expect(findOpenMenus()).toEqual(['false', 'false']);
        expect(findRowLoadingIcons()).toEqual([false, false]);
      });

      it('reports the failure as a page-level alert and shows no success toast', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Something went wrong. Please try again.',
          error: expect.any(Error),
          captureError: true,
        });
        expect(mockToast.show).not.toHaveBeenCalled();
      });

      it('reports no accepted delete', () => {
        expect(findDeleteAccepted()).toBeUndefined();
      });
    });
  });

  describe('the confirmation each format calls for', () => {
    it.each`
      format      | artifacts
      ${'DOCKER'} | ${mockImagePage.nodes}
      ${'OCI'}    | ${mockImagePage.nodes}
      ${'MAVEN'}  | ${mockMavenPackagePage.nodes}
      ${'NPM'}    | ${mockNpmPackagePage.nodes}
    `(
      'opens the confirmation on a $format artifact with that format',
      async ({ format, artifacts }) => {
        createComponent({ format, artifacts });

        findDeleteItem().props('item').action();
        await nextTick();

        expect(findDeleteModal().props()).toMatchObject({ format, target: artifacts[0] });
      },
    );
  });

  describe('deleting a hosted artifact', () => {
    beforeEach(() => {
      createComponent({ format: 'DOCKER', artifacts: mockImagePage.nodes });
    });

    it('renders the confirmation closed until a row is chosen', () => {
      expect(findDeleteModal().props()).toMatchObject({ target: null, format: 'DOCKER' });
    });

    it('opens the confirmation on the chosen row and sends nothing', async () => {
      findDeleteItem(1).props('item').action();
      await nextTick();

      expect(findDeleteModal().props('target')).toBe(mockImagePage.nodes[1]);
      expect(deleteHandler).not.toHaveBeenCalled();
    });

    describe('when the delete item is clicked', () => {
      let openMenusBefore;

      beforeEach(async () => {
        await openMenu(1);
        openMenusBefore = findOpenMenus();
        await findDeleteItem(1).find('button').trigger('click');
        await waitForPromises();
      });

      it('closes the row menu', () => {
        expect(openMenusBefore).toEqual(['false', 'true']);

        expect(findDeleteModal().props('target')).toBe(mockImagePage.nodes[1]);

        expect(findOpenMenus()).toEqual(['false', 'false']);
      });
    });

    describe('when the confirmation reports it was dismissed', () => {
      beforeEach(async () => {
        findDeleteItem().props('item').action();
        await nextTick();
        findDeleteModal().vm.$emit('change', null);
        await nextTick();
      });

      it('closes again', () => {
        expect(findDeleteModal().props('target')).toBeNull();

        expect(deleteHandler).not.toHaveBeenCalled();
      });
    });

    it('marks that row toggle alone as loading until the request ends', async () => {
      findDeleteModal().vm.$emit('confirm', mockImagePage.nodes[1]);
      await nextTick();

      expect(deleteHandler).toHaveBeenCalledTimes(1);
      expect(findRowLoading()).toEqual([false, true]);

      await waitForPromises();

      expect(findRowLoading()).toEqual([false, false]);
    });

    describe('when the confirmation is accepted', () => {
      beforeEach(async () => {
        findDeleteModal().vm.$emit('confirm', mockImagePage.nodes[1]);
        await waitForPromises();
      });

      it('issues the mutation once, addressing the confirmed artifact', () => {
        expect(deleteHandler).toHaveBeenCalledTimes(1);
        expect(deleteHandler).toHaveBeenCalledWith({
          input: { name: mockRepository.name, id: mockImagePage.nodes[1].id },
        });
      });

      it('reports the deletion as scheduled through the toast', () => {
        expect(mockToast.show).toHaveBeenCalledWith('Image successfully scheduled for deletion.');
      });

      it('reports the accepted delete once, so the page refreshes its list', () => {
        expect(findDeleteAccepted()).toHaveLength(1);
      });

      it('releases the row', () => {
        expect(findRowLoading()).toEqual([false, false]);
      });
    });

    it('surfaces a rejected deletion and reports no accepted delete', async () => {
      deleteHandler.mockResolvedValue(
        mockDeleteArtifactResponse({ errors: ['Artifact not found.'] }),
      );

      findDeleteModal().vm.$emit('confirm', mockImagePage.nodes[0]);
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith({ message: 'Artifact not found.' });
      expect(mockToast.show).not.toHaveBeenCalled();
      expect(findDeleteAccepted()).toBeUndefined();
    });
  });

  describe('deleting a hosted package', () => {
    beforeEach(() => {
      createComponent({ format: 'MAVEN', artifacts: mockMavenPackagePage.nodes });
    });

    it('names the deletion as a package', async () => {
      findDeleteModal().vm.$emit('confirm', mockMavenPackagePage.nodes[0]);
      await waitForPromises();

      expect(mockToast.show).toHaveBeenCalledWith('Package successfully scheduled for deletion.');
    });
  });
});
