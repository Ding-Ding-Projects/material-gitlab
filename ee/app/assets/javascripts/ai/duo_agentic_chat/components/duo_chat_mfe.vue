<script>
import {
  DUO_CHAT_EVENT_AGENTIC_MODE_CHANGED,
  DUO_CHAT_EVENT_HEADER_SUBTITLE_CHANGED,
  DUO_CHAT_EVENT_HEADER_TITLE_CHANGED,
  DUO_CHAT_EVENT_HISTORY_SHOW,
  DUO_CHAT_EVENT_SESSION_ID_CHANGED,
} from '@gitlab-mfe/context';
// eslint-disable-next-line no-restricted-imports
import { mapState } from 'vuex';
import { sprintf, __ } from '~/locale';
import { joinPaths } from '~/lib/utils/url_utility';
import { getSessionStorageValue } from '~/lib/utils/local_storage';
import { loadMFEModule, buildGitLabContext } from '~/mfe_loader';
import { DUO_CURRENT_WORKFLOW_STORAGE_KEY } from 'ee/ai/constants';
import { captureExceptionForDuoChat } from 'ee/ai/duo_agentic_chat/observability/sentry_utils';
import { connectDuoChat, onDuoChatEvent } from 'ee/ai/duo_chat_host';
import {
  AGENTIC_CHAT_HISTORY_ROUTE,
  MFE_POC_ROUTE,
} from 'ee/ai/duo_agents_platform/router/constants';
import { safeRouterPush } from 'ee/ai/duo_agents_platform/utils/router_utils';

// The bundled package's version, from its asset path (`.../mfes/duo-chat-<version>/`).
const bundledMfeVersion = () =>
  process.env.MFE_DUO_CHAT_PUBLIC_PATH?.match(/duo-chat-([^/]+)\/?$/)?.[1] ?? 'unknown';

/**
 * Mounts the Duo Chat MFE remote into the AI panel slot.
 *
 * The remote talks to the page over the contract channel: its mount() resolves with
 * one, and connectDuoChat binds it to duo_chat_host, so every feature that dispatches
 * a command and every onDuoChatEvent listener reaches it.
 *
 * There is no HAML mount element, so it derives context from:
 *   - window.gon (user, feature flags, API config) — same source as the page
 *   - <meta name="csrf-token"> — CSRF for REST/GraphQL mutations
 *   - <html lang> — the locale
 *   - pageData: the Duo panel's data-* attributes (duoChatPanelData, provided by
 *     init_duo_panel.js) and the AiPanel props (projectId, namespaceId,
 *     resourceId). buildGitLabContext(document.body) also reads <body>'s
 *     data-*, but buildMfeContext() replaces that pageData, so none of it is sent.
 *
 * CSP note: local mode loads the bundled copy from this instance's own assets,
 * so no CSP change is needed. A server origin (MFE_SERVER_ORIGIN, development
 * only) is cross-origin and is allowed by allow_mfe_server_origin in
 * Gitlab::ContentSecurityPolicy::ConfigLoader.
 */
export default {
  name: 'DuoChatMfe',

  inject: {
    // Provided by init_duo_panel.js.
    webSearchAllowedForGroup: { default: false },
    // The panel's data-* attributes, also from init_duo_panel.js.
    duoChatPanelData: { default: () => ({}) },
  },

  props: {
    userId: { type: String, required: false, default: null },
    projectId: { type: String, required: false, default: null },
    namespaceId: { type: String, required: false, default: null },
    rootNamespaceId: { type: String, required: false, default: null },
    resourceId: { type: String, required: false, default: null },
    mfeLocalMode: { type: Boolean, required: false, default: false },
    mfeServerOrigin: { type: String, required: false, default: null },
    // 'chat' opens the conversation in the DUO_CURRENT_WORKFLOW_STORAGE_KEY
    // sessionStorage entry, else a fresh chat. 'new' is the new-chat route, which
    // showView() leaves for 'chat'. The History tab is the native
    // DuoAgenticChatHistoryView, which writes that entry when a thread is selected.
    view: { type: String, required: false, default: 'chat' },
  },

  emits: ['change-title', 'change-subtitle', 'session-id-changed', 'change-agentic-mode'],

  data() {
    return {
      mfeUnmount: null,
    };
  },

  computed: {
    // Set by the agent picker (NewChatButton), whose new chat re-mounts the MFE.
    ...mapState(['currentAgent']),
  },

  watch: {
    // The chat and new-chat routes resolve to the same DuoChatMfe component, so
    // vue-router reuses this instance across them. Re-mount the MFE so it
    // reflects the requested view.
    view() {
      this.showView();
    },
  },

  created() {
    // Bumped by unmountMfe(), so a remote load that finishes after a re-mount or
    // destroy sees a newer value and doesn't mount a second app.
    this.mfeLoadId = 0;
    // Not reactive: nothing renders from them.
    this.disconnectChat = null;
    this.chatEventSubscriptions = [];
    this.leavingNewChat = false;
  },

  mounted() {
    // The MFE runs as a separate app and can't emit Vue events to us, so it reports
    // through the contract channel instead, which duo_chat_host fans out to these
    // listeners. They outlive each mount, so a re-mount does not re-register them.
    // `session.show` is not among them: connectDuoChat forwards it to the panel itself.
    this.chatEventSubscriptions = [
      onDuoChatEvent(DUO_CHAT_EVENT_HEADER_TITLE_CHANGED, ({ title }) =>
        this.$emit('change-title', title),
      ),
      onDuoChatEvent(DUO_CHAT_EVENT_HEADER_SUBTITLE_CHANGED, ({ subtitle }) =>
        this.$emit('change-subtitle', subtitle),
      ),
      onDuoChatEvent(DUO_CHAT_EVENT_HISTORY_SHOW, () => this.showHistory()),
      onDuoChatEvent(DUO_CHAT_EVENT_SESSION_ID_CHANGED, ({ id }) =>
        this.$emit('session-id-changed', id),
      ),
      // The panel answers by leaving this route for classic chat, which destroys this
      // component and the remote with it.
      onDuoChatEvent(DUO_CHAT_EVENT_AGENTIC_MODE_CHANGED, ({ enabled }) =>
        this.$emit('change-agentic-mode', enabled),
      ),
    ];
    this.showView();
  },

  beforeUnmount() {
    this.unmountMfe();
    this.chatEventSubscriptions.forEach((dispose) => dispose());
    this.chatEventSubscriptions = [];
  },

  methods: {
    showView() {
      // The router guard has already cleared the stored thread for the new-chat route,
      // so the chat route opens a fresh chat. Leaving the new-chat route keeps a reload
      // from clearing the thread the MFE starts, and lets "New chat" navigate again.
      if (this.view === 'new') {
        this.leavingNewChat = true;
        this.$router.replace({ name: MFE_POC_ROUTE }).catch(() => {});
        return;
      }

      // A new chat starts with the picked agent: after the new-chat route, or when
      // there is no stored thread to reopen.
      // A reopened thread keeps its own agent.
      const opensNewChat =
        this.leavingNewChat ||
        !getSessionStorageValue(DUO_CURRENT_WORKFLOW_STORAGE_KEY).value?.workflowId;
      const agent = opensNewChat ? this.currentAgent : null;
      this.leavingNewChat = false;
      this.unmountMfe();
      this.mountMfe(agent);
    },
    showHistory() {
      safeRouterPush(
        this.$router,
        { name: AGENTIC_CHAT_HISTORY_ROUTE },
        { component: 'DuoChatMfe' },
      ).catch(() => {});
    },
    buildMfeContext(agent) {
      const context = buildGitLabContext(document.body);

      // pageData is the panel's data-* attributes, which the MFE's chat parses as
      // init_duo_panel.js does, not <body>'s: those carry numeric page ids, such as
      // data-namespace-id, where the chat expects GraphQL global IDs.
      return {
        ...context,
        pageData: {
          ...this.duoChatPanelData,
          ...(this.projectId && { projectId: this.projectId }),
          ...(this.namespaceId && { namespaceId: this.namespaceId }),
          ...(this.rootNamespaceId && { rootNamespaceId: this.rootNamespaceId }),
          ...(this.userId && { userId: this.userId }),
          ...(this.resourceId && { resourceId: this.resourceId }),
          // Tells the MFE which view to open on (chat / new).
          duoChatView: this.view,
          // Whether the group allows web search, for the input actions' toggle.
          webSearchAllowedForGroup: String(Boolean(this.webSearchAllowedForGroup)),
          // pageData holds only strings, so the agent crosses as JSON.
          ...(agent && { currentAgent: JSON.stringify(agent) }),
        },
      };
    },

    unmountMfe() {
      this.mfeLoadId += 1;
      if (this.mfeUnmount && this.$refs.mfeMount) {
        this.mfeUnmount(this.$refs.mfeMount);
      }
      this.mfeUnmount = null;
      // After the remote is torn down, so the last title and subtitle its header reports
      // still reach the panel. From here duo_chat_host holds what features dispatch, and
      // replays the context to whichever chat connects next.
      this.disconnectChat?.();
      this.disconnectChat = null;
    },

    async mountMfe(agent) {
      const el = this.$refs.mfeMount;
      if (!el) return;

      // No MFE source configured: skip loading so the Module Federation runtime
      // never errors to the console. Every panel page sends one, so this only
      // guards against a stray mount.
      if (!this.mfeLocalMode && !this.mfeServerOrigin) return;

      const loadId = this.mfeLoadId;
      const isStale = () => loadId !== this.mfeLoadId || !this.$refs.mfeMount;
      let phase = 'load';

      try {
        // Local mode serves the copy of @gitlab-mfe/duo-chat that webpack bundles
        // from node_modules (see copyFilesPatterns in config/rspack.constants.js).
        const mfeUrl = this.mfeLocalMode
          ? new URL(
              joinPaths(
                '/',
                // eslint-disable-next-line @gitlab/no-hardcoded-urls -- a static asset path, not a Rails route
                window.gon?.relative_url_root || '',
                process.env.MFE_DUO_CHAT_PUBLIC_PATH,
                'mf-manifest.json',
              ),
              window.location.origin,
            )
          : new URL('mf-manifest.json', this.mfeServerOrigin);
        const { mount, unmount } = await loadMFEModule({
          remoteUrl: mfeUrl.href,
          scopeName: 'mfe_duo_chat',
          modulePath: './DuoChatApp',
          // The development server origin is the only cross-origin remote allowed.
          allowedOrigins: this.mfeLocalMode ? [] : [mfeUrl.origin],
        });

        if (isStale()) return;

        phase = 'mount';
        this.mfeUnmount = unmount;
        // mount() resolves with the chat's channel. A fresh one each time is what
        // connectDuoChat expects: it connects whichever chat is current. A remote older
        // than the contract resolves with nothing, and still runs, without it.
        const channel = await mount(el, this.buildMfeContext(agent));

        if (isStale() || !channel) return;

        this.disconnectChat = connectDuoChat(channel);
      } catch (error) {
        // eslint-disable-next-line no-console
        console.error('[MFE Panel] Failed to mount DuoChat MFE:', error);
        // A newer load replaced this one, and reports its own failure if it has one.
        if (isStale()) return;

        captureExceptionForDuoChat(error, { tags: this.mfeSentryTags(phase) });
        this.$refs.mfeMount.textContent = sprintf(__('MFE load failed: %{message}'), {
          message: error.message,
        });
      }
    },

    mfeSentryTags(phase) {
      return {
        mfe: 'duo-chat',
        mfe_phase: phase,
        // A development server (MFE_SERVER_ORIGIN) serves whatever is checked out.
        mfe_version: this.mfeLocalMode ? bundledMfeVersion() : 'dev-server',
      };
    },
  },
};
</script>

<template>
  <div ref="mfeMount" class="gl-h-full gl-overflow-auto" data-testid="duo-chat-mfe"></div>
</template>
