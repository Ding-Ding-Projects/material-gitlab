import { join } from 'node:path';
import { http, HttpResponse } from 'msw';
import produce from 'immer';
import {
  captureMissingOperation,
  captureRequest,
  getActiveVariant,
  loadFixturesMap,
  mapStaticOperationHandlers,
  respond,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import createdComplianceFrameworks from 'test_fixtures/graphql/security_policies/integration/get_compliance_frameworks_for_dropdown_created.query.graphql.json';
import projectPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project.query.graphql.json';
import groupPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_group.query.graphql.json';
import projectReadOnlyPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project_read_only.query.graphql.json';
import groupReadOnlyPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_group_read_only.query.graphql.json';
import policySchema from '../../../../app/validators/json_schemas/security_orchestration_policy.json';
import './fixture_variants/project_security_policies';
import './fixture_variants/group_security_policies';
import './fixture_variants/update_policy';
import './fixture_variants/get_file';
import './fixture_variants/security_policy_limits';
import './fixture_variants/get_group_projects';
import './fixture_variants/get_group_projects_count';
import './fixture_variants/get_security_categories_and_attributes';
import './fixture_variants/get_spp_linked_groups';
import './fixture_variants/get_spp_linked_projects_groups';
import './fixture_variants/group_security_policy_details';
import './fixture_variants/project_security_policy_details';
import './fixture_variants/create_policy_project_async';
import './fixture_variants/link_security_policy_project';
import './fixture_variants/security_policy_project_unassign';
import dastScannerProfiles from './fixture_variants/dast_scanner_profiles';
import dastSiteProfiles from './fixture_variants/dast_site_profiles';
import securityPolicyPermissions from './fixture_variants/security_policy_permissions';
import { GROUP_PATH, PROJECT_PATH } from './test_constants';
import './fixture_variants/project_security_policy_namespace';
import './fixture_variants/security_policy_namespace';
import { savePolicyAdvancedEditor } from './test_support/user_preferences';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/security_policies/integration/');
const REF_SELECTOR_FIXTURES_PATH = join(
  'tmp/tests/frontend/fixtures-ee/security_policies/integration/ref_selector/',
);
const fixtures = loadFixturesMap(FIXTURES_PATH);
const staticHandlers = mapStaticOperationHandlers(fixtures);

const PERMISSIONS_BY_PATH = {
  [PROJECT_PATH]: { owner: projectPermissions, readOnly: projectReadOnlyPermissions },
  [GROUP_PATH]: { owner: groupPermissions, readOnly: groupReadOnlyPermissions },
};

// Keyed on `fullPath` so the cached `Namespace` is always the requested one; a path with no
// recording gets no handler, so the harness reports it missing.
const permissionsFor = ({ variables }) => {
  const recordings = PERMISSIONS_BY_PATH[variables?.fullPath];
  if (!recordings) return null;

  const activeVariant = getActiveVariant(securityPolicyPermissions.query);
  if (activeVariant === securityPolicyPermissions.ERROR) return activeVariant;

  return activeVariant === securityPolicyPermissions.READ_ONLY
    ? recordings.readOnly
    : recordings.owner;
};

// Mirrors the backend's tag search: a runner matches when each search term is part of a tag.
const runnerTagsFor =
  (operationName, namespaceKey) =>
  ({ variables }) => {
    const recording = fixtures[operationName];
    if (!recording) return null;

    const terms = [variables?.tagList ?? []].flat().filter((term) => term?.trim());
    const { nodes } = recording.data[namespaceKey].runners;

    return produce(recording, (draft) => {
      draft.data[namespaceKey].runners.nodes = nodes.filter(({ tagList }) =>
        terms.every((term) => tagList.some((tag) => tag.includes(term))),
      );
    });
  };

const OPERATION_HANDLERS = {
  ...staticHandlers,
  getGroupRunnerTags: runnerTagsFor('getGroupRunnerTags', 'group'),
  getProjectRunnerTags: runnerTagsFor('getProjectRunnerTags', 'project'),
  // Only the group page sends the namespace documents until the project page joins them:
  // https://gitlab.com/groups/gitlab-org/-/work_items/25088
  securityPolicies: staticHandlers.groupSecurityPolicies,
  securityPolicyDetails: staticHandlers.groupSecurityPolicyDetails,
  // The DAST profile queries name their operations in PascalCase, which the camelCased
  // keys `loadFixturesMap` derives from the fixture filenames cannot reach.
  DastSiteProfiles: () => getActiveVariant(dastSiteProfiles.query) ?? fixtures.dastSiteProfiles,
  DastScannerProfiles: () =>
    getActiveVariant(dastScannerProfiles.query) ?? fixtures.dastScannerProfiles,
  // Lists the framework created in this test only once the create mutation was sent, as the
  // server would; the requests captured reset after each test.
  getComplianceFrameworksForDropdown: (request) =>
    snapshotRequests().createComplianceFramework
      ? createdComplianceFrameworks
      : staticHandlers.getComplianceFrameworksForDropdown(request),
  securityPolicyPermissions: permissionsFor,
};

export function handleSecurityPolicyOperation({ operationName, variables }) {
  const response = OPERATION_HANDLERS[operationName]?.({ variables });

  if (!response) {
    return null;
  }

  return HttpResponse.json(response);
}

const PROTECTED_BRANCHES_BY_SEARCH = new Map([
  ['', fixtures.restProtectedBranches],
  ['release', fixtures.restProtectedBranchesSearchRelease],
]);

export const securityPolicyRestEndpoints = [
  // Both ignore the project ID: the editor sends the dataset's `namespaceId`, not the
  // generator's project. The single lookup matches the name exactly, as the backend does.
  {
    method: 'get',
    path: '/api/:version/projects/:id/protected_branches/:name',
    name: 'protectedBranch',
    resolve: ({ params }) =>
      fixtures.restProtectedBranches.find(
        (branch) => branch.name === decodeURIComponent(params.name),
      ) ?? respond({ status: 404 }),
  },
  // A search term with no recording returns nothing, so the harness reports it missing.
  {
    method: 'get',
    path: '/api/:version/projects/:id/protected_branches',
    name: 'protectedBranches',
    resolve: ({ searchParams }) =>
      PROTECTED_BRANCHES_BY_SEARCH.get(searchParams.get('search') ?? ''),
  },
  // YAML mode asks for the policy schema to drive validation and autocomplete.
  // `getSinglePolicySchema` swallows a failed fetch, so without this the editor silently
  // loses both rather than failing a spec. Served from the file the controller renders, so
  // a spec asserting on the schema cannot drift from what the backend actually sends.
  {
    method: 'get',
    path: /\/-\/security\/policies\/schema$/,
    name: 'securityPolicySchema',
    response: policySchema,
  },
  // The advanced editor toggle saves the user's choice, then reloads the page to boot from it.
  // Any other body is left unanswered, so the harness reports it missing.
  {
    method: 'put',
    path: /\/api\/v4\/user\/preferences$/,
    name: 'updateUserPreferences',
    resolve: ({ body }) => {
      const value = body?.policy_advanced_editor;
      if (typeof value !== 'boolean') return null;

      savePolicyAdvancedEditor(value);
      return { policy_advanced_editor: value };
    },
  },
];

const missingRecording = (name, detail) => {
  captureMissingOperation(`${name} ${JSON.stringify(detail)}`);
  return new HttpResponse(null, { status: 400 });
};

const refListHandler =
  (name, recordingsBySearch) =>
  ({ request }) => {
    const search = new URL(request.url).searchParams.get('search') ?? '';

    if (!Object.hasOwn(recordingsBySearch, search)) return missingRecording(name, { search });

    const recording = recordingsBySearch[search];
    captureRequest(name, request, { search });
    return HttpResponse.json(recording, { headers: { 'x-total': String(recording.length) } });
  };

// Installed per spec with `server.use`: the shared `refSelectorRestEndpoints` answer these
// paths for every domain, ignoring the search. Read on call, so other suites load without them.
export const refSelectorHandlers = () => {
  const {
    branches,
    branchesSearchFeat,
    branchesSearchSha,
    commit,
    tags,
    tagsSearchFeat,
    tagsSearchSha,
  } = loadFixturesMap(REF_SELECTOR_FIXTURES_PATH);
  const { short_id: shortSha } = commit;

  return [
    http.get(
      /\/projects\/[^/]+\/repository\/branches(\?|$)/,
      refListHandler('refSelectorBranches', {
        '': branches,
        feat: branchesSearchFeat,
        [shortSha]: branchesSearchSha,
      }),
    ),
    http.get(
      /\/projects\/[^/]+\/repository\/tags(\?|$)/,
      refListHandler('refSelectorTags', {
        '': tags,
        feat: tagsSearchFeat,
        [shortSha]: tagsSearchSha,
      }),
    ),
    // The project ID is ignored: the app sends the GraphQL fixtures' CI project, not this repo.
    http.get(/\/projects\/[^/]+\/repository\/commits\/[^/?]+(\?|$)/, ({ request }) => {
      const sha = decodeURIComponent(new URL(request.url).pathname.split('/').pop());

      if (![shortSha, commit.id].includes(sha)) {
        return missingRecording('refSelectorCommit', { sha });
      }

      captureRequest('refSelectorCommit', request, { sha });
      return HttpResponse.json(commit);
    }),
  ];
};
