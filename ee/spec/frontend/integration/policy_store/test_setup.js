import groupPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/group_policy.query.graphql.json';
import organizationPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/organization_policy.query.graphql.json';
import { mount as mountDetail } from 'ee/policy_store/mount_detail';
import { mount as mountEditor } from 'ee/policy_store/mount_editor';
import { mount as mountList } from 'ee/policy_store/mount_list';
import {
  buildMountProps,
  registerBootstrappedApp,
  setWindowLocation,
} from './test_support/harness';
import { getText, waitForAssertion } from './test_support/dom_helpers';
import {
  GROUP_GID,
  GROUP_PATH,
  ORGANIZATION_ID,
  PROJECT_GID,
  PROJECT_PATH,
} from './test_constants';

export { GROUP_PATH, ORGANIZATION_ID, PROJECT_PATH };

const EMPTY_LIST_SVG_PATH = '/assets/illustrations/empty-state/empty-secure-add-md.svg';

const GROUP_LIST_PATH = `/groups/${GROUP_PATH}/-/security/policy_store`;
const ORGANIZATION_LIST_PATH = `/o/flightjs/-/security/policy_store`;
const PROJECT_LIST_PATH = `/${PROJECT_PATH}/-/security/policy_store`;

// Hand-copied from ee/app/views/{groups,projects,organizations}/security/policy_store/index.html.haml;
// ee/spec/requests/{groups,projects,organizations}/security/policy_store_controller_spec.rb pin
// what those views render.
const GROUP_RESOURCE = { id: GROUP_GID, fullPath: GROUP_PATH };

const LIST_PAGES = {
  [GROUP_PATH]: {
    context: { resources: [GROUP_RESOURCE], basePath: GROUP_LIST_PATH },
    props: {
      emptyListSvgPath: EMPTY_LIST_SVG_PATH,
      newPolicyPath: `${GROUP_LIST_PATH}/new`,
      organizationId: Number(ORGANIZATION_ID),
    },
    location: GROUP_LIST_PATH,
  },
  // Read-only: the view sets no new policy path.
  [PROJECT_PATH]: {
    context: {
      resources: [GROUP_RESOURCE, { id: PROJECT_GID, fullPath: PROJECT_PATH }],
      basePath: PROJECT_LIST_PATH,
    },
    props: { emptyListSvgPath: EMPTY_LIST_SVG_PATH, organizationId: Number(ORGANIZATION_ID) },
    location: PROJECT_LIST_PATH,
  },
};

const listPageFor = ({ fullPath, organizationId }) => {
  if (organizationId) {
    return {
      context: { resources: [], basePath: ORGANIZATION_LIST_PATH },
      props: {
        emptyListSvgPath: EMPTY_LIST_SVG_PATH,
        canCreatePolicy: true,
        newPolicyPath: `${ORGANIZATION_LIST_PATH}/new`,
        organizationId: Number(organizationId),
      },
      location: ORGANIZATION_LIST_PATH,
    };
  }

  if (!LIST_PAGES[fullPath]) {
    throw new Error(
      `No policy store list for "${fullPath}". Mount ${GROUP_PATH}, ${PROJECT_PATH} or an organization id.`,
    );
  }

  return LIST_PAGES[fullPath];
};

const mountPage = (mount, { id, context, props, location }) => {
  setWindowLocation(location);

  const el = document.createElement('div');
  el.id = id;
  document.body.appendChild(el);

  return registerBootstrappedApp(mount(el, buildMountProps({ context, props })));
};

/**
 * Mounts the policy store list page of a group, a project or an organization.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - GROUP_PATH or PROJECT_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 */
export function mountPolicyStoreList(resource) {
  return mountPage(mountList, { id: 'js-policy-store', ...listPageFor(resource) });
}

// GlTable renders its empty state inside a `b-table-empty-row`, which is not a policy.
const findPolicyRows = () => [
  ...document.querySelectorAll('tbody tr:not(.b-table-empty-row):not(.b-table-details)'),
];

const findPolicyNames = () => findPolicyRows().map((row) => getText(row.querySelector('td')));

export const expectListToShow = (names) =>
  waitForAssertion(() => {
    expect(findPolicyNames()).toEqual(names);
  });

const [recordedGroupPolicy] = groupPolicy.data.namespace.policyStore.policies.nodes;
const [recordedOrganizationPolicy] =
  organizationPolicy.data.organization.policyStore.policies.nodes;

export const GROUP_POLICY_ID = String(recordedGroupPolicy.id);
export const ORGANIZATION_POLICY_ID = String(recordedOrganizationPolicy.id);
export const RECORDED_GROUP_NAME = recordedGroupPolicy.group.name;
// The detail page writes only the policies whose group path is its own, so its group is the recorded one.
export const RECORDED_GROUP_PATH = recordedGroupPolicy.group.fullPath;

const RECORDED_GROUP_LIST_PATH = `/groups/${RECORDED_GROUP_PATH}/-/security/policy_store`;
const RECORDED_GROUP_CONTEXT = {
  resources: [{ id: recordedGroupPolicy.group.id, fullPath: RECORDED_GROUP_PATH }],
  basePath: RECORDED_GROUP_LIST_PATH,
};
const ORGANIZATION_CONTEXT = { resources: [], basePath: ORGANIZATION_LIST_PATH };

// Hand-copied from ee/app/views/{groups,organizations}/security/policy_store/show.html.haml;
// ee/spec/requests/{groups,organizations}/security/policy_store_controller_spec.rb pin what
// those views render.
const detailPageFor = ({ fullPath, organizationId, policyId }) => {
  if (organizationId) {
    return {
      context: ORGANIZATION_CONTEXT,
      props: {
        organizationId: Number(organizationId),
        policyId,
        canUpdatePolicy: true,
        canDeletePolicy: true,
        editPath: `${ORGANIZATION_LIST_PATH}/${policyId}/edit`,
      },
      location: `${ORGANIZATION_LIST_PATH}/${policyId}`,
    };
  }

  if (fullPath !== RECORDED_GROUP_PATH) {
    throw new Error(
      `No policy store detail page for "${fullPath}". Mount RECORDED_GROUP_PATH or an organization id.`,
    );
  }

  return {
    context: RECORDED_GROUP_CONTEXT,
    props: {
      organizationId: Number(ORGANIZATION_ID),
      policyId,
      canUpdatePolicy: true,
      canDeletePolicy: true,
      editPath: `${RECORDED_GROUP_LIST_PATH}/${policyId}/edit`,
    },
    location: `${RECORDED_GROUP_LIST_PATH}/${policyId}`,
  };
};

/**
 * Mounts the policy store detail page of a group or an organization.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - RECORDED_GROUP_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 * @param {string} resource.policyId - GROUP_POLICY_ID or ORGANIZATION_POLICY_ID.
 */
export function mountPolicyStoreDetail(resource) {
  return mountPage(mountDetail, { id: 'js-policy-store-detail', ...detailPageFor(resource) });
}

// Hand-copied from ee/app/views/groups/security/policy_store/_editor.html.haml and
// ee/app/views/organizations/security/policy_store/edit.html.haml; the request specs above
// pin what those views render.
const editorPageFor = ({ fullPath, organizationId, policyId }) => {
  if (organizationId) {
    return {
      context: ORGANIZATION_CONTEXT,
      props: { organizationId: Number(organizationId), policyId },
      location: `${ORGANIZATION_LIST_PATH}/${policyId}/edit`,
    };
  }

  if (fullPath !== RECORDED_GROUP_PATH) {
    throw new Error(
      `No policy store editor for "${fullPath}". Mount RECORDED_GROUP_PATH or an organization id.`,
    );
  }

  return {
    context: RECORDED_GROUP_CONTEXT,
    props: { organizationId: Number(ORGANIZATION_ID), policyId },
    location: `${RECORDED_GROUP_LIST_PATH}/${policyId}/edit`,
  };
};

/**
 * Mounts the policy store edit page of a group or an organization. The level comes from the
 * page's resources, as the view writes them.
 *
 * @param {Object} resource
 * @param {string} [resource.fullPath] - RECORDED_GROUP_PATH.
 * @param {string} [resource.organizationId] - The organization, instead of a path.
 * @param {string} resource.policyId - GROUP_POLICY_ID or ORGANIZATION_POLICY_ID.
 */
export function mountPolicyStoreEditor(resource) {
  return mountPage(mountEditor, { id: 'js-policy-store', ...editorPageFor(resource) });
}
