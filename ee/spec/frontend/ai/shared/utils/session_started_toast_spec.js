import { showSessionStartedToast } from 'ee/ai/shared/utils/session_started_toast';
import { openAgentSessionInPanel } from 'ee/notes/utils/open_agent_session';
import { visitUrl } from '~/lib/utils/url_utility';

jest.mock('ee/notes/utils/open_agent_session');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

describe('showSessionStartedToast', () => {
  let toast;
  let trackEvent;

  const showToast = () =>
    showSessionStartedToast({
      toast,
      trackEvent,
      sessionId: 7,
      sessionUrl: '/gitlab-org/gitlab/-/automate/agent-sessions/7',
      source: 'fix_pipeline',
    });

  beforeEach(() => {
    toast = { show: jest.fn() };
    trackEvent = jest.fn();
    showToast();
  });

  it('shows a toast with a View session action', () => {
    expect(toast.show).toHaveBeenCalledWith('Session started', {
      action: { text: 'View session', onClick: expect.any(Function) },
    });
  });

  it('does not track or navigate before the action is used', () => {
    expect(trackEvent).not.toHaveBeenCalled();
    expect(visitUrl).not.toHaveBeenCalled();
  });

  describe('when the action is used', () => {
    describe('with a usable Duo panel', () => {
      beforeEach(() => {
        openAgentSessionInPanel.mockReturnValue(true);
        toast.show.mock.calls[0][1].action.onClick();
      });

      it('opens the session in the panel', () => {
        expect(openAgentSessionInPanel).toHaveBeenCalledWith(7);
        expect(visitUrl).not.toHaveBeenCalled();
      });

      it('tracks the click with the source', () => {
        expect(trackEvent).toHaveBeenCalledWith(
          'click_view_session_action_on_session_started_toast',
          {
            label: 'fix_pipeline',
          },
        );
      });
    });

    describe('without a usable Duo panel', () => {
      beforeEach(() => {
        openAgentSessionInPanel.mockReturnValue(false);
        toast.show.mock.calls[0][1].action.onClick();
      });

      it('navigates to the session page', () => {
        expect(visitUrl).toHaveBeenCalledWith('/gitlab-org/gitlab/-/automate/agent-sessions/7');
      });
    });
  });
});
