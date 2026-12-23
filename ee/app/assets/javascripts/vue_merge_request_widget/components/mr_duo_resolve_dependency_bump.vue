<script>
import { GlToastMixin } from '@gitlab/ui';
import DuoWorkflowAction from 'ee/ai/shared/widgets/duo_workflow_action.vue';
import { relativePathToAbsolute } from '~/lib/utils/url_utility';
import { buildFixPipelineContext } from '~/ci/utils';
import { RESOLVE_DEPENDENCY_BUMP_AGENT_PRIVILEGES } from '~/duo_agent_platform/constants';
import InternalEvents from '~/tracking/internal_events';
import { s__ } from '~/locale';
import { projectAutomateAgentSessionPath } from 'ee/lib/utils/path_helpers/project';
import { showSessionStartedToast } from 'ee/ai/shared/utils/session_started_toast';
import getDependencyBumpBreakingChangesAvailable from '../queries/get_dependency_bump_breaking_changes_available.query.graphql';

export default {
  name: 'MrWidgetPipelineDuoResolveDependencyBump',
  components: {
    DuoWorkflowAction,
  },
  mixins: [GlToastMixin, InternalEvents.mixin()],
  props: {
    pipeline: {
      type: Object,
      required: true,
    },
    mergeRequestPath: {
      type: String,
      required: true,
    },
    targetProjectFullPath: {
      type: String,
      required: true,
    },
    sourceBranch: {
      type: String,
      required: true,
    },
    iid: {
      type: [Number, String],
      required: false,
      default: null,
    },
  },
  apollo: {
    isAvailable: {
      query: getDependencyBumpBreakingChangesAvailable,
      variables() {
        return {
          projectPath: this.targetProjectFullPath,
          iid: `${this.iid}`,
        };
      },
      skip() {
        return !this.targetProjectFullPath || !this.iid;
      },
      update(data) {
        return Boolean(data?.project?.mergeRequest?.duoDependencyBumpBreakingChangesAvailable);
      },
      error() {
        this.isAvailable = false;
      },
    },
  },
  data() {
    return {
      isAvailable: false,
    };
  },
  computed: {
    pipelineUrl() {
      if (this.pipeline?.path) {
        return relativePathToAbsolute(this.pipeline.path, gon.gitlab_url);
      }
      return null;
    },
    additionalContext() {
      return buildFixPipelineContext({
        source: this.pipeline?.source,
        sourceBranch: this.sourceBranch,
        mergeRequestPath: relativePathToAbsolute(this.mergeRequestPath, gon.gitlab_url),
      });
    },
    buttonText() {
      return s__('Pipeline|Resolve breaking changes with Duo');
    },
  },
  methods: {
    onAgentFlowStarted(data) {
      showSessionStartedToast({
        toast: this.$toast,
        trackEvent: this.trackEvent,
        sessionId: data.id,
        sessionUrl: projectAutomateAgentSessionPath(this.targetProjectFullPath, data.id),
        source: this.$options.SOURCE,
      });
    },
  },
  RESOLVE_DEPENDENCY_BUMP_AGENT_PRIVILEGES,
  SOURCE: 'merge_request_dependency_bump',
};
</script>

<template>
  <div v-if="isAvailable && pipelineUrl" class="gl-pt-2">
    <duo-workflow-action
      workflow-definition="resolve_dependency_bump/v1"
      :goal="pipelineUrl"
      :project-path="targetProjectFullPath"
      :hover-message="buttonText"
      :source-branch="sourceBranch"
      :merge-request-id="iid"
      :agent-privileges="$options.RESOLVE_DEPENDENCY_BUMP_AGENT_PRIVILEGES"
      :additional-context="additionalContext"
      :source="$options.SOURCE"
      @agent-flow-started="onAgentFlowStarted"
    >
      {{ buttonText }}
    </duo-workflow-action>
  </div>
</template>
