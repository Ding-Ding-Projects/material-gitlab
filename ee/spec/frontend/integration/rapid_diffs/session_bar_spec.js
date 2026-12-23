import discussions from 'test_fixtures/rapid_diffs/integration/discussions_with_failed_session.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { eventHub } from 'ee/ai/events/panel';
import { waitAndClick, waitForElement, within } from 'ee_jest/integration/helpers/test_helpers';
import { mountMergeRequestRapidDiffsApp } from './test_setup';

const [
  {
    notes: [sessionNote],
  },
] = discussions;

const findSessionBar = () => {
  const note = document.getElementById(`note_${sessionNote.id}`);

  return note ? within(note).queryByTestId('note-session-bar') : null;
};

const findViewSession = () => {
  const bar = findSessionBar();

  return bar ? within(bar).queryByTestId('note-session-bar-view-session') : null;
};

describe('Session bar in Rapid Diffs', () => {
  describe('with a failed session', () => {
    setupBeforeEach(async () => {
      await mountMergeRequestRapidDiffsApp({ discussionsVariant: 'withFailedDiffSession' });
      await waitForElement(findSessionBar);
    });

    it('shows why the session failed', () => {
      expect(findSessionBar().textContent.replace(/\s+/g, ' ')).toContain(
        'GitLab Duo failed · The CI job for the session failed',
      );
    });

    describe('when clicking View session', () => {
      beforeEach(async () => {
        jest.spyOn(eventHub, '$emit');
        await waitAndClick(findViewSession);
      });

      it('opens the session', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith('SHOW_SESSION', {
          id: getIdFromGraphQLId(sessionNote.duo_session_id_triggered),
        });
      });
    });
  });
});
