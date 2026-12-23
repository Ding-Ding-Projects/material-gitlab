<script>
import { GlButton, GlIcon, GlSprintf } from '@gitlab/ui';
import { DuoAnimatedLoadingText } from '@gitlab/duo-ui';
import { s__, sprintf } from '~/locale';
import { InternalEvents } from '~/tracking';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { eventHub, SHOW_SESSION } from 'ee/ai/events/panel';
import { i18n } from 'ee/ai/constants';
import {
  getAgentStatusBorderClass,
  getAgentStatusIconVariant,
  getFailureCause,
} from 'ee/ai/duo_agents_platform/utils';
import {
  SESSION_INPUT_REQUIRED_STATUSES,
  SESSION_STATUS_CREATED,
  SESSION_STATUS_RUNNING,
  SESSION_STATUS_FAILED,
  SESSION_STATUS_STOPPED,
  SESSION_STATUS_PAUSED,
  SESSION_STATUS_FINISHED,
  SESSION_STATUS_IDLE,
} from 'ee/ai/duo_agents_platform/constants';

const VIEW_SESSION_LABEL = s__('DuoAgentsPlatform|View session #%{sessionId}');

const NOTE_SESSION_BAR_STATUS_CONFIGS = [
  {
    matches: (status) => status === SESSION_STATUS_FAILED,
    phrase: s__('DuoAgentPlatform|%{agentName} failed'),
  },
  {
    matches: (status) => status === SESSION_STATUS_STOPPED,
    phrase: s__('DuoAgentPlatform|%{agentName} session was canceled'),
  },
  {
    matches: (status) => status === SESSION_STATUS_PAUSED,
    phrase: s__('DuoAgentPlatform|%{agentName} session is paused'),
  },
  {
    matches: (status) => SESSION_INPUT_REQUIRED_STATUSES.has(status),
    phrase: s__('DuoAgentPlatform|%{agentName} needs input'),
  },
];

export default {
  name: 'NoteSessionBar',
  components: { DuoAnimatedLoadingText, GlButton, GlIcon, GlSprintf },
  mixins: [InternalEvents.mixin()],
  props: {
    sessionId: {
      type: String,
      required: true,
    },
    status: {
      type: String,
      required: false,
      default: null,
    },
    failureCause: {
      type: String,
      required: false,
      default: null,
    },
  },
  computed: {
    hideSessionBar() {
      return !this.status || [SESSION_STATUS_FINISHED, SESSION_STATUS_IDLE].includes(this.status);
    },
    activeConfig() {
      return NOTE_SESSION_BAR_STATUS_CONFIGS.find(({ matches }) => matches(this.status));
    },
    isCreated() {
      return this.status === SESSION_STATUS_CREATED;
    },
    cause() {
      return getFailureCause({ status: this.status, failureCause: this.failureCause });
    },
    isRunning() {
      return this.status === SESSION_STATUS_RUNNING;
    },
    isAnimated() {
      return this.isCreated || this.isRunning;
    },
    animatedMessages() {
      return this.isCreated ? [s__('DuoAgentPlatform|%{name} is getting started')] : [];
    },
    showStatusIcon() {
      return Boolean(this.activeConfig) && !this.isAnimated;
    },
    barClasses() {
      if (this.isAnimated) return [];

      return ['gl-border-l gl-pl-3', getAgentStatusBorderClass(this.status.toUpperCase())];
    },
    statusIcon() {
      return getAgentStatusIconVariant(this.status.toUpperCase());
    },
    phraseTemplate() {
      return this.activeConfig?.phrase ?? null;
    },
    numericSessionId() {
      return getIdFromGraphQLId(this.sessionId);
    },
    viewSessionLabel() {
      return sprintf(VIEW_SESSION_LABEL, { sessionId: this.numericSessionId });
    },
  },
  methods: {
    openSession() {
      this.trackEvent('click_view_session_link_in_note_session_bar', { label: this.status });
      eventHub.$emit(SHOW_SESSION, { id: this.numericSessionId });
    },
  },
  gitlabDuo: i18n.GITLAB_DUO,
};
</script>

<template>
  <div
    v-if="!hideSessionBar"
    class="gl-flex gl-gap-3 gl-py-2 gl-pr-4 gl-leading-20 gl-text-default"
    :class="barClasses"
    data-testid="note-session-bar"
  >
    <span v-if="showStatusIcon" class="gl-shrink-0">
      <gl-icon
        :name="statusIcon.icon"
        :size="12"
        :variant="statusIcon.variant"
        class="gl-align-middle"
        data-testid="note-session-bar-status-icon"
      />
    </span>
    <span
      class="gl-min-w-0 gl-break-words"
      :class="{ 'gl-flex gl-flex-wrap gl-items-center': isAnimated }"
    >
      <duo-animated-loading-text
        v-if="isAnimated"
        class="gl-flex"
        :name="$options.gitlabDuo"
        :messages="animatedMessages"
        data-testid="note-session-bar-animated-text"
      />
      <span v-else role="status" data-testid="note-session-bar-text">
        <gl-sprintf v-if="phraseTemplate" :message="phraseTemplate">
          <template #agentName>
            <strong>{{ $options.gitlabDuo }}</strong>
          </template>
        </gl-sprintf>
        <template v-if="cause">
          <span> · </span><span data-testid="note-session-bar-cause">{{ cause }}</span>
        </template>
      </span>
      <span class="gl-ml-2 gl-inline-flex gl-items-center gl-gap-2 gl-whitespace-nowrap">
        <span aria-hidden="true">·</span>
        <gl-button
          variant="link"
          :aria-label="viewSessionLabel"
          data-testid="note-session-bar-view-session"
          @click="openSession"
        >
          {{ s__('DuoAgentsPlatform|View session') }}
        </gl-button>
      </span>
    </span>
  </div>
</template>
