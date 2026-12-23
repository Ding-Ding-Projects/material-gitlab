import { captureException } from '~/sentry/sentry_browser_wrapper';
import getCommitAgentSessionsQuery from '../queries/commit_agent_sessions.query.graphql';

// Fetches one commit's sessions. A popover only repositions when the component that renders it
// re-renders, so popovers fetch in their owner and pass the sessions down to the row.
export default {
  data() {
    return {
      agentSessions: null,
      agentSessionsRef: '',
    };
  },
  apollo: {
    agentSessions: {
      query: getCommitAgentSessionsQuery,
      variables() {
        return { projectPath: this.projectPath, ref: this.agentSessionsRef };
      },
      skip() {
        return !this.agentSessionsRef || !this.showsAgentSessions || !this.projectPath;
      },
      update: (data) => data.project?.repository?.commit?.agentSessions ?? null,
      error(error) {
        captureException(error);
      },
    },
  },
  methods: {
    requestAgentSessions(ref) {
      if (ref !== this.agentSessionsRef) this.agentSessions = null;
      this.agentSessionsRef = ref;
    },
  },
};
