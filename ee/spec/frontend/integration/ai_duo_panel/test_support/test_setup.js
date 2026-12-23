/**
 * Shared mounting and DOM vocabulary for the Duo chat frontend integration specs,
 * both the agentic surface and the classic one.
 *
 * Helpers are added by the MR that first needs them, so nothing here is
 * unused. This file therefore grows across the series rather than arriving
 * complete.
 */
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { duoChatGlobalState, CHAT_MODES } from 'ee/ai/state';
import AiPanel from 'ee/ai/components/ai_panel.vue';
import { createApolloProvider } from 'ee/ai/graphql';
import { infoToggleStatesVar } from 'ee/ai/graphql/state';
import { createRouter } from 'ee/ai/duo_agents_platform/router/ai_panel_router';
import { clearSessionsQueryVariables } from 'ee/ai/duo_agents_platform/utils/sessions_query_state';
import createStore from 'ee/ai/tanuki_bot/store';
import { fullMount, getText, screen } from 'ee_jest/integration/helpers/test_helpers';
import { installWebSocketMock, restoreWebSocket } from './websocket_mock';

Vue.use(VueApollo);
Vue.use(VueRouter);

const NAMESPACE_ID = 'gid://gitlab/Group/1';

// Load-bearing for every mount: without it `checkNamespaceAvailability` disables
// the chat and the "select a default namespace" empty state masks everything else.
// Spread rather than repeated so the reason has one home.
const NAMESPACE_SELECTED_PROPS = { defaultNamespaceSelected: true };

/**
 * Mirrors the production wiring in `ee/ai/init_duo_panel.js`: the same values
 * feed `chatConfiguration.defaultProps` (consumed as route props) and the
 * `AiPanel` props (bound on `<router-view>`), so specs set them in one place.
 */
export const buildChatConfiguration = ({ defaultProps = {}, ...overrides } = {}) => ({
  agenticTitle: 'GitLab Duo Agentic Chat',
  classicTitle: 'GitLab Duo Chat',
  defaultProps: {
    isAgenticAvailable: true,
    isClassicAvailable: false,
    // Required by both state managers, which scope per-user storage keys with it.
    userId: 'gid://gitlab/User/1',
    namespaceId: NAMESPACE_ID,
    rootNamespaceId: NAMESPACE_ID,
    ...NAMESPACE_SELECTED_PROPS,
    duoSettingsPath: '/groups/gitlab-org/-/settings/gitlab_duo',
    chatDisabledReason: '',
    isDuoDisabled: false,
    isDuoDisabledNonAdmin: false,
    // Read by `createRouter` to decide the startup route, so it belongs here
    // rather than only on the panel props.
    shouldShowBlockedState: false,
    containerType: 'group',
    canStartTrial: false,
    isTrialExpired: false,
    forceAgenticModeForCoreDuoUsers: false,
    canBuyAddon: false,
    userModelSelectionEnabled: false,
    // Required prop on the blocked-state view, always set by init_duo_panel.js.
    accessDenied: false,
    identityVerificationRequired: false,
    // Gates the Sessions tab in the navigation rail.
    isDuoAgentPlatformEnabled: true,
    ...defaultProps,
  },
  ...overrides,
});

/**
 * Classic-chat counterpart of `buildChatConfiguration`. Flipping the two
 * availability flags is what routes every rail toggle to `CLASSIC_CHAT_*` and
 * keeps `isAgenticMode` false. `autoExpand` is separately load-bearing:
 * `createRouter` starts on `CLOSED_ROUTE` without it, so no chat body renders.
 */
export const buildClassicChatConfiguration = ({ defaultProps = {}, ...overrides } = {}) =>
  buildChatConfiguration({
    autoExpand: true,
    defaultProps: {
      isAgenticAvailable: false,
      isClassicAvailable: true,
      ...defaultProps,
    },
    ...overrides,
  });

const mountedWrappers = [];

// Mount helpers are wrapped so `teardownDuoChatTest` can destroy every wrapper
// itself; see its docblock for why.
const trackMountedWrapper =
  (mount) =>
  (...args) => {
    const wrapper = mount(...args);
    mountedWrappers.push(wrapper);
    return wrapper;
  };

/**
 * Mounts the whole AI sidebar (navigation rail + router + chat), which is what the
 * navigation rail, the agent picker and anything keyed off `$route.name` need.
 *
 * `namespace` selects which index component the Sessions route resolves to, the same
 * way `init_duo_panel.js` does in production. It defaults to `user` because that is
 * what every spec here needed before the side panel had its own namespace.
 */
export const mountAISidebar = trackMountedWrapper(
  ({
    chatConfiguration = buildChatConfiguration(),
    propsData = {},
    namespace = 'user',
    provide = {},
  } = {}) => {
    const { defaultProps } = chatConfiguration;
    return fullMount(AiPanel, {
      store: createStore(),
      router: createRouter('/', namespace, chatConfiguration),
      apolloProvider: createApolloProvider(),
      propsData: {
        chatDisabledReason: defaultProps.chatDisabledReason,
        shouldShowBlockedState: defaultProps.shouldShowBlockedState,
        userId: defaultProps.userId,
        projectId: defaultProps.projectId,
        namespaceId: defaultProps.namespaceId,
        rootNamespaceId: defaultProps.rootNamespaceId,
        userModelSelectionEnabled: defaultProps.userModelSelectionEnabled,
        ...propsData,
      },
      provide: {
        isSidePanelView: true,
        chatConfiguration,
        badgeType: 'beta',
        ...provide,
      },
    });
  },
);

/**
 * Resets everything the panel persists between mounts: web storage (which holds
 * the selected model and the current workflow id), and the `duoChatGlobalState`
 * observable, the session details overlay's open state (`infoToggleStatesVar`) and
 * the sessions lists' saved filters and pagination, which are module-scoped and
 * therefore survive unmounting.
 *
 * `chatMode` has to be set here rather than inferred from the chat
 * configuration: it is the panel's own single source of truth for which surface
 * is active, and a classic spec that leaves it on `AGENTIC` gets agentic routes
 * from every rail toggle.
 */
export const clearPanelStorage = ({ chatMode = CHAT_MODES.AGENTIC } = {}) => {
  window.localStorage.clear();
  window.sessionStorage.clear();
  duoChatGlobalState.chatMode = chatMode;
  duoChatGlobalState.commands = [];
  duoChatGlobalState.focusChatInput = false;
  duoChatGlobalState.lastRoutePerTab = {};
  infoToggleStatesVar({});
  clearSessionsQueryVariables();
};

/**
 * `beforeEach` body for every spec that renders the chat. Fakes the websocket
 * transport -- installed even where no prompt is sent, so that an unexpected
 * connection attempt is caught by the fake instead of reaching the real
 * `WebSocket` -- and drops panel state left behind by an earlier test.
 *
 * Specs that drive a workflow install their GraphQL handlers on top of this.
 */
export const setupDuoChatTest = ({ chatMode } = {}) => {
  installWebSocketMock();
  clearPanelStorage({ chatMode });
};

/**
 * `afterEach` counterpart. Destroys the mounted wrappers itself, before
 * restoring the websocket and panel state, because `beforeUnmount` hooks can
 * still read them. Leaving that to VTU's `enableAutoDestroy` would invert the
 * order: `shared_test_setup.js` registers it in the root block, so it runs
 * after any `afterEach` a spec registers inside a `describe`. It still runs
 * afterwards as a safety net -- destroying twice is a no-op.
 */
export const teardownDuoChatTest = () => {
  try {
    mountedWrappers.forEach((wrapper) => wrapper.destroy());
  } finally {
    // Still runs if a destroy() throws, so nothing leaks into the next test.
    mountedWrappers.length = 0;
    restoreWebSocket();
    clearPanelStorage();
  }
};

// --- finders -----------------------------------------------------------------
// All return DOM nodes (or null) so specs assert against the real rendered DOM.

// Null-safe in the container so nesting two lookups still honours the contract
// above: a missing outer element yields null rather than throwing.
const byTestId = (testId, container = document) =>
  container?.querySelector(`[data-testid="${testId}"]`) ?? null;

export const findChatToggle = () => byTestId('ai-chat-toggle');
export const findHistoryToggle = () => byTestId('ai-history-toggle');
export const findSessionsToggle = () => byTestId('ai-sessions-toggle');

// The blocked state replaces the usual tabs when Duo is off for the container.
// Named for its testid rather than `findEmptyState`, which the chat's own
// `gl-duo-chat-empty-state` takes.
export const findDuoDisabledToggle = () => byTestId('duo-disabled-toggle');

export const findDuoChatMfe = () => byTestId('duo-chat-mfe');
export const findThreadListPanel = () => byTestId('duo-chat-threads');
export const findAgentSessionsPanel = () => byTestId('agent-sessions');

/** The individual rows of the thread list found by `findThreadListPanel`. */
export const findThreadBoxes = () => screen.queryAllByTestId('chat-threads-thread-box');

/** The history row whose title holds `text`, or null. */
export const findThreadBoxWithText = (text) =>
  Array.from(findThreadBoxes()).find((box) => box.textContent.includes(text)) ?? null;

export const findChatComponent = () => byTestId('chat-component');

export const findEmptyState = () => byTestId('gl-duo-chat-empty-state');
export const findMessages = () => document.querySelectorAll('.duo-chat-message');

export const findPanelHeading = () => byTestId('content-container-title');
export const panelHeadingText = () => {
  const heading = findPanelHeading();
  return heading === null ? null : getText(heading);
};

// The prompt footer is the cleanest discriminator between the classic chat view
// and the history list: the list hides it, the conversation shows it. Both are
// asserted through the DOM because this suite bans reaching into the router or
// the route-derived computeds.
export const isShowingClassicChatView = () => byTestId('chat-footer') !== null;
export const isShowingClassicListView = () => findThreadBoxes().length > 0;
