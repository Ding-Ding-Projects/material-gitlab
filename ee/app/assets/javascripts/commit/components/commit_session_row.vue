<script>
import { GlIcon, GlLink, GlSkeletonLoader } from '@gitlab/ui';
import { eventHub, SHOW_SESSION, SHOW_SESSIONS } from 'ee/ai/events/panel';
import { getChatPanelConfig } from 'ee/ai/utils/chat_panel_config';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { n__, s__, sprintf } from '~/locale';
import { InternalEvents } from '~/tracking';
import commitAgentSessionsMixin from '../mixins/commit_agent_sessions_mixin';

export default {
  name: 'CommitSessionRow',
  components: {
    GlIcon,
    GlLink,
    GlSkeletonLoader,
  },
  mixins: [InternalEvents.mixin(), commitAgentSessionsMixin],
  props: {
    // Shape planned for Commit.agentSessions: { count, nodes: [{ id, webPath }] }
    sessions: {
      type: Object,
      required: false,
      default: null,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    // Puts a separator before the link, for rows that follow other text on the same line.
    separated: {
      type: Boolean,
      required: false,
      default: false,
    },
    // Names the commit in the side panel's list of its sessions.
    commitSha: {
      type: String,
      required: false,
      default: '',
    },
    // The click_agent_session_link label for the surface.
    trackingLabel: {
      type: String,
      required: false,
      default: '',
    },
    // Requests the sessions of the commit at projectPath and commitSha instead of reading
    // `sessions`, for surfaces that show one commit. Lists pass `sessions` from their own query.
    fetchSessions: {
      type: Boolean,
      required: false,
      default: false,
    },
    // eslint-disable-next-line vue/no-unused-properties -- read by commitAgentSessionsMixin
    projectPath: {
      type: String,
      required: false,
      default: '',
    },
  },
  computed: {
    // eslint-disable-next-line vue/no-unused-properties -- read by commitAgentSessionsMixin
    showsAgentSessions() {
      return this.fetchSessions;
    },
    rowSessions() {
      const sessions = this.fetchSessions ? this.agentSessions : this.sessions;
      return { count: sessions?.count ?? 0, nodes: sessions?.nodes ?? [] };
    },
    count() {
      return this.rowSessions.count;
    },
    firstSession() {
      return this.rowSessions.nodes[0];
    },
    href() {
      return this.firstSession?.webPath;
    },
    label() {
      if (this.count === 1) return s__('DuoAgentsPlatform|Session');

      return sprintf(
        n__(
          'DuoAgentsPlatform|%{count} session',
          'DuoAgentsPlatform|%{count} sessions',
          this.count,
        ),
        { count: this.count },
      );
    },
  },
  watch: {
    commitSha: {
      immediate: true,
      handler(sha) {
        this.requestAgentSessions(sha);
      },
    },
  },
  methods: {
    openSession(event) {
      // Tracked before the early returns so new-tab opens are counted too.
      this.trackEvent(
        'click_agent_session_link',
        this.trackingLabel ? { label: this.trackingLabel } : {},
      );

      const { metaKey, ctrlKey, shiftKey, altKey } = event;
      if (metaKey || ctrlKey || shiftKey || altKey) return;
      const ids = this.rowSessions.nodes.map((node) => getIdFromGraphQLId(node.id));
      // Pages without the Duo panel follow the link.
      if (!ids.every(Boolean) || !getChatPanelConfig()) return;

      event.preventDefault();
      if (this.count > 1) {
        eventHub.$emit(SHOW_SESSIONS, { ids, commitSha: this.commitSha });
      } else {
        eventHub.$emit(SHOW_SESSION, { id: ids[0] });
      }
    },
  },
};
</script>

<template>
  <gl-skeleton-loader v-if="loading" :height="16" :width="120">
    <circle cx="8" cy="8" r="8" />
    <rect x="24" y="4" width="96" height="8" rx="4" />
  </gl-skeleton-loader>
  <span v-else-if="count > 0 && href" class="gl-text-sm">
    <!-- The break after the dot keeps it at the end of the line when the link wraps. -->
    <template v-if="separated"
      ><span aria-hidden="true" class="gl-mr-3" data-testid="commit-session-separator">·</span
      ><wbr /></template
    ><gl-link
      :href="href"
      class="gl-inline-flex gl-items-center gl-align-middle !gl-text-inherit"
      :class="separated ? 'gl-gap-2' : 'gl-gap-3'"
      data-testid="commit-session-row"
      @click="openSession"
    >
      <gl-icon name="session-ai" />
      {{ label }}
    </gl-link>
  </span>
</template>
