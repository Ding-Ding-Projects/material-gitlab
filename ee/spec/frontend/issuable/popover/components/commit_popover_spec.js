import { GlPopover } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CommitPopoverContent from 'ee/commit/components/commit_popover_content.vue';
import getCommitAgentSessionsQuery from 'ee/commit/queries/commit_agent_sessions.query.graphql';
import { agentSessions, sessionsResponse } from 'ee_jest/commit/mock_data';
import CommitPopover from '~/issuable/popover/components/commit_popover.vue';
import commitQuery from '~/issuable/popover/queries/commit.query.graphql';

Vue.use(VueApollo);

const projectPath = 'gitlab-org/gitlab-test';
const commitSha = 'abc123de';
describe('CommitPopover (EE)', () => {
  let wrapper;
  let mockApollo;
  let sessionsHandler;

  const createComponent = ({ commitAgentSessions = true } = {}) => {
    sessionsHandler = jest.fn().mockReturnValue(sessionsResponse);
    mockApollo = createControlledMockApollo([
      [commitQuery, jest.fn()],
      [getCommitAgentSessionsQuery, sessionsHandler],
    ]);

    wrapper = shallowMountExtended(CommitPopover, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: { target: document.createElement('a'), commitSha, projectPath },
      provide: { glFeatures: { commitAgentSessions } },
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

      expect(sessionsHandler).toHaveBeenCalledWith({ projectPath, ref: commitSha });
      expect(findContent().props('sessions')).toEqual(agentSessions);
    });

    it('passes no sessions for a failed request', async () => {
      await mockApollo.rejectQuery(getCommitAgentSessionsQuery, new Error('Request failed'));

      expect(sessionsHandler).toHaveBeenCalled();
      expect(findContent().props('sessions')).toBeNull();
    });
  });

  describe('with the commitAgentSessions flag off', () => {
    beforeEach(async () => {
      createComponent({ commitAgentSessions: false });
      await showPopover();
    });

    it('does not request the sessions', () => {
      expect(sessionsHandler).not.toHaveBeenCalled();
    });
  });
});
