import { http, HttpResponse } from 'msw';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import * as urlUtility from '~/lib/utils/url_utility';
import { captureRequest, lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { server } from 'ee_jest/integration/server';
import {
  findToastMessages,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  getConfiguredFlows,
  getDuoWorkflowStatusCheck,
} from 'ee_jest/integration/work_items/fixture_variants';
import { GRAPHQL_VARIANTS } from './fixture_variants/merge_request_widget';
import {
  findResolveConflictsWithDuoButton,
  findResolveDependencyBumpButton,
  findViewSessionToastAction,
  mountMergeRequestWidget,
} from './test_setup';

describe('Merge request widget session started toast', () => {
  const { bindInternalEventDocument } = useMockInternalEventsTracking();
  let trackEventSpy;
  let visitUrlSpy;

  afterEach(() => {
    document.getElementById('gl-toaster')?.remove();
  });

  beforeEach(() => {
    ({ trackEventSpy } = bindInternalEventDocument());
    visitUrlSpy = jest.spyOn(urlUtility, 'visitUrl').mockImplementation(() => {});
    setQueryVariant(getDuoWorkflowStatusCheck).flowAllowed();
    setQueryVariant(getConfiguredFlows).withDeveloperFlow();
    server.use(
      http.post(/\/api\/v4\/ai\/duo_workflows\/workflows$/, async ({ request }) => {
        captureRequest('startDuoWorkflow', request, await request.clone().json());
        return HttpResponse.json({ id: 7 });
      }),
    );
  });

  describe.each`
    description                                 | state                                   | findButton                           | source                             | definition
    ${'the merge request has conflicts'}        | ${'FAST_FORWARD_WITH_AUTOMATIC_REBASE'} | ${findResolveConflictsWithDuoButton} | ${'merge_request_code_conflict'}   | ${'developer/v1'}
    ${'the merge request is a dependency bump'} | ${'FAILED_PIPELINE'}                    | ${findResolveDependencyBumpButton}   | ${'merge_request_dependency_bump'} | ${'resolve_dependency_bump/v1'}
  `('when $description', ({ state, findButton, source, definition }) => {
    setupBeforeEach(async () => {
      mountMergeRequestWidget(state);

      if (source === 'merge_request_dependency_bump') {
        setQueryVariant(GRAPHQL_VARIANTS.getDependencyBumpBreakingChangesAvailable).available();
      }

      await waitForElement(findButton);
    });

    describe('when the user starts the flow', () => {
      beforeEach(() => waitAndClick(findButton));

      it('starts the flow', async () => {
        await waitForAssertion(() => {
          expect(lastRequestVariables('startDuoWorkflow')).toMatchObject({
            workflow_definition: definition,
            source,
          });
        });
      });

      it('confirms with a Session started toast', async () => {
        await waitForAssertion(() => {
          expect(findToastMessages()).toContain('Session started');
        });
      });

      describe('when the user opens the session from the toast', () => {
        beforeEach(() => waitAndClick(findViewSessionToastAction));

        it('opens the session', () => {
          expect(visitUrlSpy).toHaveBeenCalledWith(
            expect.stringMatching(/\/automate\/agent-sessions\/7$/),
          );
        });

        it('tracks the click with the trigger source', () => {
          expect(trackEventSpy).toHaveBeenCalledWith(
            'click_view_session_action_on_session_started_toast',
            { label: source },
            undefined,
          );
        });
      });
    });
  });
});
