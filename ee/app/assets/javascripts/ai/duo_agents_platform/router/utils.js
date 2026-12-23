import {
  AGENT_PLATFORM_PROJECT_PAGE,
  AGENT_PLATFORM_GROUP_PAGE,
  AGENT_PLATFORM_USER_PAGE,
  AGENT_PLATFORM_SIDE_PANEL_PAGE,
} from '../constants';
import {
  AGENTIC_CHAT_BLOCKED_ROUTE,
  AGENTIC_CHAT_NEW_ROUTE,
  AGENTIC_CHAT_SHOW_ROUTE,
  MFE_POC_ROUTE,
  MFE_POC_NEW_ROUTE,
} from './constants';

export { getDefaultRouteForTab } from './default_route';

export const getNamespaceIndexComponent = (namespace) => {
  if (!namespace) {
    throw new Error(`The namespace argument must be passed to the Vue Router`);
  }

  switch (namespace) {
    case AGENT_PLATFORM_PROJECT_PAGE:
      return () =>
        import(
          /* webpackChunkName: 'duo_project_agents_platform_index' */ '../namespace/project/project_agents_platform_index.vue'
        );
    case AGENT_PLATFORM_USER_PAGE:
      return () =>
        import(
          /* webpackChunkName: 'duo_user_agents_platform_index' */ '../namespace/user/user_agents_platform_index.vue'
        );
    case AGENT_PLATFORM_SIDE_PANEL_PAGE:
      return () =>
        import(
          /* webpackChunkName: 'duo_agent_session_inbox' */ '../panel/agent_session_inbox.vue'
        );
    default:
      return undefined;
  }
};

export const getMcpServersIndexComponent = (namespace) => {
  if (!namespace) {
    throw new Error(`The namespace argument must be passed to the Vue Router`);
  }

  switch (namespace) {
    case AGENT_PLATFORM_PROJECT_PAGE:
      return () =>
        import(
          /* webpackChunkName: 'duo_project_mcp_servers_index' */ '../namespace/project/project_mcp_servers_index.vue'
        );
    case AGENT_PLATFORM_GROUP_PAGE:
      return () =>
        import(
          /* webpackChunkName: 'duo_group_mcp_servers_index' */ '../namespace/group/group_mcp_servers_index.vue'
        );
    default:
      return undefined;
  }
};

let previousRoute = null;
export const getPreviousRoute = () => previousRoute;
export const setPreviousRoute = (route) => {
  previousRoute = route;
};

// Agentic chat routes and the MFE route that replaces each in the panel.
// Only agentic chat moves to the MFE; classic chat stays native. Components that
// navigate to an agentic chat route themselves (the history view selecting a
// thread or starting a new chat, the SHOW_NEW_CHAT event) are redirected by the
// panel router rather than taught about the MFE. The blocked state goes too: the
// MFE renders it from the panel data it receives as pageData.
const MFE_POC_ROUTE_REDIRECTS = {
  [AGENTIC_CHAT_SHOW_ROUTE]: MFE_POC_ROUTE,
  [AGENTIC_CHAT_NEW_ROUTE]: MFE_POC_NEW_ROUTE,
  [AGENTIC_CHAT_BLOCKED_ROUTE]: MFE_POC_ROUTE,
};

/**
 * Returns the MFE route that replaces a native chat route, if any.
 * @param {string} routeName - The route being navigated to
 * @returns {string|null} The MFE route name, or null to keep the route
 */
export const getMfePocRedirect = (routeName) => MFE_POC_ROUTE_REDIRECTS[routeName] ?? null;
