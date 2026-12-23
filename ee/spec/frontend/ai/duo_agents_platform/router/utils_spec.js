import {
  getNamespaceIndexComponent,
  getMcpServersIndexComponent,
  getPreviousRoute,
  setPreviousRoute,
  getDefaultRouteForTab,
  getMfePocRedirect,
} from 'ee/ai/duo_agents_platform/router/utils';
import {
  AGENTIC_CHAT_SHOW_ROUTE,
  AGENTIC_CHAT_NEW_ROUTE,
  AGENTIC_CHAT_HISTORY_ROUTE,
  AGENTIC_CHAT_BLOCKED_ROUTE,
  CLASSIC_CHAT_SHOW_ROUTE,
  CLASSIC_CHAT_NEW_ROUTE,
  CLASSIC_CHAT_HISTORY_ROUTE,
  AGENTS_PLATFORM_INDEX_ROUTE,
  MFE_POC_ROUTE,
  MFE_POC_NEW_ROUTE,
} from 'ee/ai/duo_agents_platform/router/constants';

import ProjectAgentsPlatformIndex from 'ee/ai/duo_agents_platform/namespace/project/project_agents_platform_index.vue';
import UserAgentsPlatformIndex from 'ee/ai/duo_agents_platform/namespace/user/user_agents_platform_index.vue';
import ProjectMcpServersIndex from 'ee/ai/duo_agents_platform/namespace/project/project_mcp_servers_index.vue';
import GroupMcpServersIndex from 'ee/ai/duo_agents_platform/namespace/group/group_mcp_servers_index.vue';
import AgentSessionInbox from 'ee/ai/duo_agents_platform/panel/agent_session_inbox.vue';

describe('getNamespaceIndexComponent', () => {
  describe('when namespace is not provided', () => {
    it('throws an error', () => {
      expect(() => getNamespaceIndexComponent()).toThrow(
        'The namespace argument must be passed to the Vue Router',
      );
    });
  });

  describe.each`
    namespace       | expectedComponent             | expectedComponentName
    ${'project'}    | ${ProjectAgentsPlatformIndex} | ${'ProjectAgentsPlatformIndex'}
    ${'user'}       | ${UserAgentsPlatformIndex}    | ${'UserAgentsPlatformIndex'}
    ${'side_panel'} | ${AgentSessionInbox}          | ${'AgentSessionInbox'}
    ${'group'}      | ${undefined}                  | ${'undefined'}
    ${'unknown'}    | ${undefined}                  | ${'undefined'}
  `('when namespace is $namespace', ({ namespace, expectedComponent, expectedComponentName }) => {
    let loader;

    beforeEach(() => {
      loader = getNamespaceIndexComponent(namespace);
    });

    it(`returns lazy loader for ${expectedComponentName}`, async () => {
      if (expectedComponent) {
        expect(typeof loader).toBe('function');
        const { default: component } = await loader();
        expect(component).toBe(expectedComponent);
      } else {
        expect(loader).toBeUndefined();
      }
    });
  });
});

describe('getMcpServersIndexComponent', () => {
  describe('when namespace is not provided', () => {
    it('throws an error', () => {
      expect(() => getMcpServersIndexComponent()).toThrow(
        'The namespace argument must be passed to the Vue Router',
      );
    });
  });

  describe.each`
    namespace    | expectedComponent         | expectedComponentName
    ${'project'} | ${ProjectMcpServersIndex} | ${'ProjectMcpServersIndex'}
    ${'group'}   | ${GroupMcpServersIndex}   | ${'GroupMcpServersIndex'}
    ${'user'}    | ${undefined}              | ${'undefined'}
    ${'unknown'} | ${undefined}              | ${'undefined'}
  `('when namespace is $namespace', ({ namespace, expectedComponent, expectedComponentName }) => {
    let loader;

    beforeEach(() => {
      loader = getMcpServersIndexComponent(namespace);
    });

    it(`returns lazy loader for ${expectedComponentName}`, async () => {
      if (expectedComponent) {
        expect(typeof loader).toBe('function');
        const { default: component } = await loader();
        expect(component).toBe(expectedComponent);
      } else {
        expect(loader).toBeUndefined();
      }
    });
  });
});

describe('Previous route', () => {
  beforeEach(() => {
    setPreviousRoute(null);
  });

  it('sets and gets a route', () => {
    const route = { name: 'test_route', params: { id: '123' } };
    setPreviousRoute(route);
    expect(getPreviousRoute()).toBe(route);
  });

  describe('when not set', () => {
    it('returns null', () => {
      expect(getPreviousRoute()).toBeNull();
    });
  });
});

describe('getDefaultRouteForTab', () => {
  it.each`
    tab           | isAgenticMode | expected
    ${'chat'}     | ${true}       | ${AGENTIC_CHAT_SHOW_ROUTE}
    ${'chat'}     | ${false}      | ${CLASSIC_CHAT_SHOW_ROUTE}
    ${'new'}      | ${true}       | ${AGENTIC_CHAT_NEW_ROUTE}
    ${'new'}      | ${false}      | ${CLASSIC_CHAT_NEW_ROUTE}
    ${'history'}  | ${true}       | ${AGENTIC_CHAT_HISTORY_ROUTE}
    ${'history'}  | ${false}      | ${CLASSIC_CHAT_HISTORY_ROUTE}
    ${'sessions'} | ${true}       | ${AGENTS_PLATFORM_INDEX_ROUTE}
  `('maps $tab (agentic=$isAgenticMode) to $expected', ({ tab, isAgenticMode, expected }) => {
    expect(getDefaultRouteForTab(tab, isAgenticMode)).toBe(expected);
  });
});

describe('getMfePocRedirect', () => {
  it.each`
    routeName                     | expected
    ${AGENTIC_CHAT_SHOW_ROUTE}    | ${MFE_POC_ROUTE}
    ${AGENTIC_CHAT_NEW_ROUTE}     | ${MFE_POC_NEW_ROUTE}
    ${AGENTIC_CHAT_BLOCKED_ROUTE} | ${MFE_POC_ROUTE}
    ${CLASSIC_CHAT_SHOW_ROUTE}    | ${null}
    ${CLASSIC_CHAT_NEW_ROUTE}     | ${null}
    ${AGENTIC_CHAT_HISTORY_ROUTE} | ${null}
    ${MFE_POC_ROUTE}              | ${null}
  `('maps $routeName to $expected', ({ routeName, expected }) => {
    expect(getMfePocRedirect(routeName)).toBe(expected);
  });
});
