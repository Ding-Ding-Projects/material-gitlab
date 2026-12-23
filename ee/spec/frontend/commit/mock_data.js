export const agentSessions = {
  __typename: 'CommitAgentSessionConnection',
  count: 1,
  nodes: [
    {
      __typename: 'DuoWorkflow',
      id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/1',
      webPath: '/gitlab-org/gitlab-test/-/automate/agent-sessions/1',
    },
  ],
};

export const sessionsResponse = {
  data: {
    project: {
      __typename: 'Project',
      id: 'gid://gitlab/Project/1',
      repository: {
        __typename: 'Repository',
        commit: { __typename: 'Commit', id: 'gid://gitlab/Commit/abc123', agentSessions },
      },
    },
  },
};
