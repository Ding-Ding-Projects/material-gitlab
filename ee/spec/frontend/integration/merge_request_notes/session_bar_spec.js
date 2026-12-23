import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { eventHub } from 'ee/ai/events/panel';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { waitAndClick, waitForElement, within } from 'ee_jest/integration/helpers/test_helpers';
import restMergeRequestDiscussionsVariants from './fixture_variants/rest_merge_request_discussions';
import { findNote, mountMergeRequestNotesApp } from './test_setup';

const failedSessionNote = restMergeRequestDiscussionsVariants.WITH_FAILED_SESSION.flatMap(
  ({ notes }) => notes,
).find(({ duo_session_status: status }) => status === 'failed');

const findSessionBar = () => {
  const note = findNote(failedSessionNote);

  return note ? within(note).queryByTestId('note-session-bar') : null;
};

const findViewSession = () => {
  const bar = findSessionBar();

  return bar ? within(bar).queryByTestId('note-session-bar-view-session') : null;
};

describe('Session bar on the merge request overview', () => {
  describe('with a failed session', () => {
    setupBeforeEach(async () => {
      setQueryVariant(restMergeRequestDiscussionsVariants).withFailedSession();
      await mountMergeRequestNotesApp();
      await waitForElement(findSessionBar);
    });

    it('shows why the session failed', () => {
      expect(findSessionBar().textContent.replace(/\s+/g, ' ')).toContain(
        'GitLab Duo failed · The CI job for the session failed',
      );
    });

    it('renders a View session link', () => {
      expect(findViewSession().textContent).toContain('View session');
    });

    describe('when clicking View session', () => {
      beforeEach(async () => {
        jest.spyOn(eventHub, '$emit');
        await waitAndClick(findViewSession);
      });

      it('opens the session', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith('SHOW_SESSION', {
          id: getIdFromGraphQLId(failedSessionNote.duo_session_id_triggered),
        });
      });
    });
  });
});
