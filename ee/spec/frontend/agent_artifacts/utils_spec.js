import {
  focusPanel,
  formatEventName,
  formatEventTime,
  formatSessionName,
  formatTriggerEventType,
  formatUsage,
  getClientType,
  groupSessionLinks,
  usageEmptyTooltip,
} from 'ee/agent_artifacts/utils';
import { buildLinkConnection, mockGroupedSessionLinks, mockSessionLinksNode } from './mock_data';

describe('focusPanel', () => {
  let panel;

  beforeEach(() => {
    panel = document.createElement('div');
    document.body.appendChild(panel);
  });

  afterEach(() => {
    panel.remove();
  });

  it('focuses the panel, focusable only until focus leaves it', () => {
    focusPanel(panel);
    expect(document.activeElement).toBe(panel);
    expect(panel.getAttribute('tabindex')).toBe('-1');

    panel.blur();
    expect(panel.hasAttribute('tabindex')).toBe(false);
  });

  it('keeps a tabindex the panel already has', () => {
    panel.setAttribute('tabindex', '0');
    focusPanel(panel);
    panel.blur();

    expect(panel.getAttribute('tabindex')).toBe('0');
  });

  it('does nothing without a panel', () => {
    expect(() => focusPanel(undefined)).not.toThrow();
  });
});

describe('formatSessionName', () => {
  describe('when a flow type is present', () => {
    it('formats the flow type', () => {
      expect(formatSessionName({ flowType: 'code_review/v1', source: 'GITLAB_DUO' })).toBe(
        'Code review/v1',
      );
    });
  });

  it.each([
    ['cursor', 'Cursor (glab)'],
    ['codex', 'Codex (glab)'],
    ['claude-code', 'Claude (glab)'],
    [null, 'Claude (glab)'],
  ])('names a glab session with the %s agent type after its agent', (agentType, label) => {
    expect(formatSessionName({ flowType: null, source: 'CLAUDE_CODE_GLAB', agentType })).toBe(
      label,
    );
  });

  describe('when there is no flow type', () => {
    it.each([
      ['CLAUDE_CODE_GLAB', 'Claude (glab)'],
      ['CLAUDE_CODE_COMPLIANCE_API', 'Claude (Compliance API)'],
    ])('falls back to the %s source label', (source, label) => {
      expect(formatSessionName({ flowType: null, source })).toBe(label);
    });

    it('falls back to the MCP source label', () => {
      expect(formatSessionName({ flowType: null, source: 'MCP' })).toBe('GitLab MCP server');
    });
  });

  it('falls back to the generic agent session name without a flow type or known source', () => {
    expect(formatSessionName({ flowType: null })).toBe('Agent session');
  });
});

describe('getClientType', () => {
  describe.each([null, undefined])('when agentType is %s', (agentType) => {
    it('returns the GitLab Duo default', () => {
      expect(getClientType({ agentType })).toEqual({
        name: 'GitLab Duo',
        icon: 'tanuki-ai',
      });
    });
  });

  it.each([
    ['claude-code', 'Claude'],
    ['claude-ai', 'Claude.ai'],
    ['opencode', 'OpenCode'],
    ['cursor', 'Cursor'],
    ['codex', 'Codex'],
  ])('returns the named entry for known agent type %s', (agentType, name) => {
    expect(getClientType({ agentType })).toEqual({ name });
  });

  it('humanises unknown agent types instead of falling back to GitLab Duo', () => {
    expect(getClientType({ agentType: 'some-new-agent' })).toEqual({ name: 'Some new agent' });
  });

  describe('when the session source is MCP', () => {
    describe.each(['unknown', null, undefined])('when agentType is %s', (agentType) => {
      it('returns the GitLab MCP server with the GitLab logo', () => {
        expect(getClientType({ source: 'MCP', agentType })).toEqual({
          name: 'GitLab MCP server',
          icon: 'tanuki',
        });
      });
    });

    it('keeps the name of a recognised agent type', () => {
      expect(getClientType({ source: 'MCP', agentType: 'cursor' })).toEqual({ name: 'Cursor' });
    });
  });

  describe('when the source is not MCP', () => {
    it('humanises the unknown agent type', () => {
      expect(getClientType({ source: 'CLAUDE_CODE_GLAB', agentType: 'unknown' })).toEqual({
        name: 'Unknown',
      });
    });
  });
});

describe('formatEventName', () => {
  describe('with ai_ prefix', () => {
    it.each([
      ['ai_agent_session_ended', 'Agent session ended'],
      ['ai_llm_input_sent', 'Llm input sent'],
      ['ai_tool_invoked', 'Tool invoked'],
    ])('converts %s to %s', (input, expected) => {
      expect(formatEventName(input)).toBe(expected);
    });
  });

  describe('without ai_ prefix', () => {
    it('capitalises the first letter and replaces underscores with spaces', () => {
      expect(formatEventName('tool_execution')).toBe('Tool execution');
    });
  });

  describe('falsy input guard', () => {
    it.each([null, undefined, ''])('returns an empty string for %s', (input) => {
      expect(formatEventName(input)).toBe('');
    });
  });
});

describe('formatEventTime', () => {
  it('returns the clock time with seconds', () => {
    expect(formatEventTime('2026-12-10T13:29:41.123Z')).toBe('13:29:41');
  });

  it('returns a time it cannot read as it is', () => {
    expect(formatEventTime('not a time')).toBe('not a time');
  });
});

describe('groupSessionLinks', () => {
  it('groups links into the items the session started from and created', () => {
    expect(groupSessionLinks(mockSessionLinksNode)).toEqual(mockGroupedSessionLinks);
  });

  it('leaves out links whose item the user cannot read', () => {
    const { created } = groupSessionLinks(mockSessionLinksNode);

    expect(created.map(({ id }) => id)).toEqual([
      'gid://gitlab/MergeRequest/12',
      'gid://gitlab/WorkItem/32',
      'gid://gitlab/Note/22',
    ]);
  });

  it('titles a pipeline with its ID and links to it without a reference', () => {
    const { startedFrom } = groupSessionLinks(mockSessionLinksNode);

    expect(startedFrom.find(({ kind }) => kind === 'pipeline')).toEqual({
      id: 'gid://gitlab/Ci::Pipeline/41',
      kind: 'pipeline',
      title: 'Pipeline #41',
      reference: null,
      url: '/gitlab-org/security-scanner/-/pipelines/41',
    });
  });

  it('leaves out pipeline links whose pipeline the user cannot read', () => {
    const { startedFrom, created } = groupSessionLinks(mockSessionLinksNode);

    expect([...startedFrom, ...created].filter(({ kind }) => kind === 'pipeline')).toHaveLength(1);
  });

  it('names a comment after its author without escaping the name', () => {
    const session = {
      noteLinks: {
        nodes: [
          {
            linkType: 'TRIGGERED',
            note: { id: 'gid://gitlab/Note/1', url: '/note', author: { name: "O'Brien" } },
          },
        ],
      },
    };

    expect(groupSessionLinks(session).startedFrom[0].title).toBe("Comment by O'Brien");
  });

  it('names a comment without an author with a generic title', () => {
    const session = {
      noteLinks: {
        nodes: [
          {
            linkType: 'TRIGGERED',
            note: { id: 'gid://gitlab/Note/1', url: '/note', author: null },
          },
        ],
      },
    };

    expect(groupSessionLinks(session).startedFrom[0].title).toBe('Comment');
  });

  describe('session links', () => {
    const buildSession = (linkedSession) => ({
      workflowLinks: {
        nodes: [
          {
            id: 'gid://gitlab/Ai::DuoWorkflows::WorkflowWorkflow/1',
            linkType: 'SOURCE',
            linkedSession,
          },
        ],
      },
    });

    it('groups the session a session was restarted from under startedFrom', () => {
      const session = buildSession({
        id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/7',
        flowType: 'chat',
        webPath: '/group/project/-/automate/agent-sessions/7',
      });

      expect(groupSessionLinks(session).startedFrom).toEqual([
        {
          id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/7',
          kind: 'linkedSession',
          title: 'Chat',
          reference: '#7',
          url: '/group/project/-/automate/agent-sessions/7',
        },
      ]);
    });

    describe('when the flow type is null', () => {
      it('falls back to a generic title', () => {
        const session = buildSession({
          id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/7',
          flowType: null,
          webPath: null,
        });

        expect(groupSessionLinks(session).startedFrom[0]).toMatchObject({
          title: 'Agent session',
          reference: '#7',
          url: null,
        });
      });
    });

    it('leaves out a link whose session the user cannot read', () => {
      expect(groupSessionLinks(buildSession(null))).toEqual({
        startedFrom: [],
        created: [],
        hasMore: false,
      });
    });
  });

  it.each([
    ['empty connections', { mergeRequestLinks: { nodes: [] }, noteLinks: { nodes: [] } }],
    ['missing connections', { id: 'gid://gitlab/Ai::Governance::Session/1' }],
    [
      'null connections',
      { mergeRequestLinks: null, noteLinks: null, workItemLinks: null, pipelineLinks: null },
    ],
    ['no session', null],
  ])('returns empty groups for %s', (_, session) => {
    expect(groupSessionLinks(session)).toEqual({ startedFrom: [], created: [], hasMore: false });
  });

  describe.each([
    'mergeRequestLinks',
    'noteLinks',
    'workItemLinks',
    'pipelineLinks',
    'workflowLinks',
  ])('when %s has a next page', (key) => {
    it('reports more links', () => {
      const session = { ...mockSessionLinksNode, [key]: buildLinkConnection(key, [], true) };

      expect(groupSessionLinks(session).hasMore).toBe(true);
    });
  });

  describe('when no connection has a next page', () => {
    it('does not report more links', () => {
      expect(groupSessionLinks(mockSessionLinksNode).hasMore).toBe(false);
    });
  });

  describe('when a connection has no page info', () => {
    it('does not report more links', () => {
      const session = {
        mergeRequestLinks: { nodes: [], pageInfo: null },
        noteLinks: { nodes: [] },
      };

      expect(groupSessionLinks(session).hasMore).toBe(false);
    });
  });
});

describe('formatTriggerEventType', () => {
  it.each`
    value                    | expected
    ${'MENTION'}             | ${'Mention'}
    ${'MERGE_REQUEST_READY'} | ${'Merge request marked ready'}
    ${'WIKI_PAGE_HOOKS'}     | ${'Wiki page events'}
    ${null}                  | ${null}
    ${undefined}             | ${null}
    ${'NONE'}                | ${null}
    ${'UNKNOWN'}             | ${null}
  `('returns $expected for $value', ({ value, expected }) => {
    expect(formatTriggerEventType(value)).toBe(expected);
  });
});

describe('formatUsage', () => {
  it.each`
    usage                                       | expected
    ${{ status: 'AVAILABLE', credits: 12.5 }}   | ${'12.5 credits'}
    ${{ status: 'AVAILABLE', credits: 3.456 }}  | ${'3.456 credits'}
    ${{ status: 'AVAILABLE', credits: 1 }}      | ${'1 credit'}
    ${{ status: 'AVAILABLE', credits: 1.0004 }} | ${'1 credit'}
    ${{ status: 'AVAILABLE', credits: 0.9996 }} | ${'1 credit'}
    ${{ status: 'AVAILABLE', credits: 0 }}      | ${'0 credits'}
    ${{ status: 'AVAILABLE', credits: 0.0004 }} | ${'0 credits'}
    ${{ status: 'AVAILABLE', credits: 12345 }}  | ${'12,345 credits'}
    ${{ status: 'PENDING', credits: null }}     | ${'—'}
    ${{ status: 'UNAVAILABLE', credits: null }} | ${'—'}
    ${null}                                     | ${'—'}
    ${undefined}                                | ${'—'}
  `('formats $usage as $expected', ({ usage, expected }) => {
    expect(formatUsage(usage)).toBe(expected);
  });
});

describe('usageEmptyTooltip', () => {
  it.each`
    description                                   | session                                                                                                                  | expected
    ${'a connected agent session'}                | ${{ source: 'CLAUDE_CODE_GLAB', agentType: 'claude-code', usage: null }}                                                 | ${'Only GitLab Duo sessions use GitLab Credits.'}
    ${'a pending GitLab Duo session'}             | ${{ source: 'GITLAB_DUO', agentType: null, usage: { status: 'PENDING' } }}                                               | ${"Billing hasn't reported credits for this session yet. It updates about every 6 hours."}
    ${'a session without ClickHouse'}             | ${{ source: 'GITLAB_DUO', agentType: null, usage: { status: 'UNAVAILABLE', unavailableReason: 'ANALYTICS_OFF' } }}       | ${'Usage requires ClickHouse for analytics.'}
    ${'a group without a recent sync'}            | ${{ source: 'GITLAB_DUO', agentType: null, usage: { status: 'UNAVAILABLE', unavailableReason: 'NO_RECENT_SYNC' } }}      | ${"Billing hasn't reported any GitLab Credits in the last 90 days."}
    ${'an external agent run through Duo'}        | ${{ source: 'GITLAB_DUO', agentType: 'claude-code', usage: { status: 'UNAVAILABLE', unavailableReason: 'NOT_BILLED' } }} | ${"Billed to the user. GitLab doesn't record these credits per session yet."}
    ${'a pending external agent run through Duo'} | ${{ source: 'GITLAB_DUO', agentType: 'opencode', usage: { status: 'PENDING' } }}                                         | ${"Billed to the user. GitLab doesn't record these credits per session yet."}
    ${'an unbilled GitLab Duo session'}           | ${{ source: 'GITLAB_DUO', agentType: null, usage: { status: 'UNAVAILABLE', unavailableReason: 'NOT_BILLED' } }}          | ${"No billed credits recorded for this session. Promotional and beta usage isn't billed per session."}
  `('explains $description', ({ session, expected }) => {
    expect(usageEmptyTooltip(session)).toBe(expected);
  });
});
