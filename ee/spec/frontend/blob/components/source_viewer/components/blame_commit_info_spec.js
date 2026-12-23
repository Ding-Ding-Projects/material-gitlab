import { GlPopover } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CommitPopoverContent from 'ee/commit/components/commit_popover_content.vue';
import getCommitAgentSessionsQuery from 'ee/commit/queries/commit_agent_sessions.query.graphql';
import { agentSessions, sessionsResponse } from 'ee_jest/commit/mock_data';
import BlameCommitInfo from '~/blob/components/source_viewer/components/blame_commit_info.vue';

Vue.use(VueApollo);

const projectPath = 'gitlab-org/gitlab-test';
const commit = {
  title: 'Commit title',
  authoredDate: '2024-01-01',
  authorName: 'Test Author',
  webPath: '/commit/abc123',
  sha: 'abc123def456',
  hasAgentSession: true,
};
describe('BlameCommitInfo (EE)', () => {
  let wrapper;
  let mockApollo;
  let sessionsHandler;

  const createComponent = (props = {}) => {
    sessionsHandler = jest.fn().mockReturnValue(sessionsResponse);
    mockApollo = createControlledMockApollo([[getCommitAgentSessionsQuery, sessionsHandler]]);

    wrapper = shallowMountExtended(BlameCommitInfo, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: { commit, projectPath, ...props },
      provide: { glFeatures: { commitAgentSessions: true } },
    });
  };

  const findPopover = () => wrapper.findComponent(GlPopover);
  const findContent = () => wrapper.findComponent(CommitPopoverContent);

  const showPopover = async () => {
    findPopover().vm.$emit('show');
    await nextTick();
  };

  describe('before the popover shows', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not request the sessions', () => {
      expect(sessionsHandler).not.toHaveBeenCalled();
    });
  });

  describe('once the popover shows', () => {
    beforeEach(async () => {
      createComponent();
      await showPopover();
    });

    it("requests the commit's sessions and passes them on", async () => {
      await mockApollo.resolveQuery(getCommitAgentSessionsQuery);

      expect(sessionsHandler).toHaveBeenCalledWith({ projectPath, ref: commit.sha });
      expect(findContent().props('sessions')).toEqual(agentSessions);
    });
  });

  describe('once the popover shows again for the same commit', () => {
    beforeEach(async () => {
      createComponent();
      await showPopover();
      await mockApollo.resolveQuery(getCommitAgentSessionsQuery);
      await showPopover();
    });

    it('keeps the sessions', () => {
      expect(findContent().props('sessions')).toEqual(agentSessions);
    });
  });

  describe('once the popover shows for a different commit', () => {
    const otherCommit = { ...commit, sha: 'fedcba987654' };

    beforeEach(async () => {
      createComponent();
      await showPopover();
      await mockApollo.resolveQuery(getCommitAgentSessionsQuery);
      // Blame keys its rows by index, so a row can be given another commit.
      await wrapper.setProps({ commit: otherCommit });
      await showPopover();
    });

    it("passes no sessions while the new commit's sessions load", () => {
      expect(findContent().props('sessions')).toBeNull();
    });

    it("requests the new commit's sessions", async () => {
      await mockApollo.resolveQuery(getCommitAgentSessionsQuery);

      expect(sessionsHandler).toHaveBeenLastCalledWith({ projectPath, ref: otherCommit.sha });
    });
  });

  describe('once the popover shows for a commit without a session', () => {
    beforeEach(async () => {
      createComponent({ commit: { ...commit, hasAgentSession: false } });
      await showPopover();
    });

    it('does not request the sessions', () => {
      expect(sessionsHandler).not.toHaveBeenCalled();
    });
  });

  describe('without a project path', () => {
    beforeEach(async () => {
      createComponent({ projectPath: '' });
      await showPopover();
    });

    it('does not request the sessions', () => {
      expect(sessionsHandler).not.toHaveBeenCalled();
    });
  });
});
