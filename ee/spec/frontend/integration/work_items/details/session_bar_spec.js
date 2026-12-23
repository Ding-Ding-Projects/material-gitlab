import workItemNotesFailedSession from 'test_fixtures/graphql/work_items/integration/work_item_notes_by_iid_features_failed_session.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { eventHub } from 'ee/ai/events/panel';
import * as testHelpers from 'ee_jest/integration/helpers/test_helpers';
import * as workItemsHelpers from 'ee_jest/integration/work_items/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { workItemNotesByIidFeatures as workItemNotesByIidFeaturesVariants } from 'ee_jest/integration/work_items/fixture_variants';
import {
  setupWorkItemsListApollo,
  createWorkItemsListRouter,
  setupWorkItemsDrawerHooks,
  mountWorkItemsListApp,
} from '../drawer_shared_test_helpers';

setupWorkItemsListApollo();

const sessionNote =
  workItemNotesFailedSession.data.namespace.workItem.features.notes.discussions.nodes
    .flatMap(({ notes }) => notes.nodes)
    .find(({ duoTriggeredSession }) => duoTriggeredSession);

const findNote = () => document.getElementById(`note_${getIdFromGraphQLId(sessionNote.id)}`);

const findSessionBar = () => {
  const note = findNote();

  return note ? testHelpers.within(note).queryByTestId('note-session-bar') : null;
};

const findViewSession = () => {
  const bar = findSessionBar();

  return bar ? testHelpers.within(bar).queryByTestId('note-session-bar-view-session') : null;
};

describe('Session bar on a work item', () => {
  describe('with a failed session', () => {
    const router = createWorkItemsListRouter();

    setupWorkItemsDrawerHooks();

    setupBeforeEach(async () => {
      setQueryVariant(workItemNotesByIidFeaturesVariants).failedSession();
      mountWorkItemsListApp({ router });
      await testHelpers.waitForElement(workItemsHelpers.findIssueToEdit);
      await workItemsHelpers.selectIssue();
      await testHelpers.waitForElement(findSessionBar);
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
        await testHelpers.waitAndClick(findViewSession);
      });

      it('opens the session', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith('SHOW_SESSION', {
          id: getIdFromGraphQLId(sessionNote.duoTriggeredSession.id),
        });
      });
    });
  });
});
