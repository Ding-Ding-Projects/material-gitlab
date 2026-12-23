import { openAgentSessionInPanel } from 'ee/notes/utils/open_agent_session';
import { visitUrl } from '~/lib/utils/url_utility';
import { s__ } from '~/locale';

export const VIEW_SESSION_EVENT = 'click_view_session_action_on_session_started_toast';

export const showSessionStartedToast = ({ toast, trackEvent, sessionId, sessionUrl, source }) => {
  toast.show(s__('DuoAgentPlatform|Session started'), {
    action: {
      text: s__('DuoAgentPlatform|View session'),
      onClick: () => {
        trackEvent(VIEW_SESSION_EVENT, { label: source });

        if (!openAgentSessionInPanel(sessionId)) {
          visitUrl(sessionUrl);
        }
      },
    },
  });
};
