import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { within } from '@testing-library/vue';
import namespaceWorkItemFeaturesFixture from 'test_fixtures/graphql/work_items/integration/namespace_work_item_features.query.graphql.json';
import WorkItemsRoot from '~/work_items/components/app.vue';
import { createRouter } from '~/work_items/router';
import { apolloProvider } from '~/graphql_shared/issuable_client';
import {
  createPaneledViewMountPoint,
  createPortalElement,
} from 'ee_jest/integration/work_items/test_helpers';
import { setFeatureFlags, setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  namespaceWorkItemFeatures,
  workItemDecisions,
} from 'ee_jest/integration/work_items/fixture_variants';
import {
  assignRouter,
  fullMount,
  screen,
  waitAndClick,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';

Vue.use(VueApollo);

describe('Work item decision log integration test', () => {
  const { iid, namespace } = namespaceWorkItemFeaturesFixture.data.namespace.workItem;
  const { fullPath } = namespace;

  const withinPortal = () => within(document.getElementById('contextual-panel-portal'));
  const findHeaderButton = () => screen.queryByTestId('decision-log-header-button');
  const findEmptyState = () => withinPortal().queryByTestId('decision-log-empty-state');
  const findDecisionCount = () => withinPortal().queryByTestId('decision-log-count');
  const findDecisionItems = () => withinPortal().queryAllByTestId('decision-log-item');
  const findNewDecisionButton = () => withinPortal().queryByTestId('new-decision-button');

  // The drawer hands the decision log off to the full page, so mount the full page directly.
  const mountWorkItemPage = async () => {
    setFeatureFlags({ decisionLog: true });
    setQueryVariant(namespaceWorkItemFeatures).withDecisionLog();

    const router = assignRouter(createRouter, {
      fullPath,
      routerPath: 'work_items',
      routerLocation: `/work_items/work_items/${iid}`,
    });

    fullMount(WorkItemsRoot, {
      router,
      apolloProvider,
      attachTo: createPaneledViewMountPoint(),
      propsData: { rootPageFullPath: fullPath },
      provide: {
        isGroup: false,
        fullPath,
        groupPath: 'gitlab-org',
        workItemType: 'Issue',
        isSignedIn: true,
        initialSort: 'created_desc',
        isServiceDeskSupported: false,
      },
    });

    await waitForElement(findHeaderButton);
  };

  beforeAll(() => {
    createPortalElement();
  });

  beforeEach(async () => {
    await apolloProvider.defaultClient.cache.reset();
  });

  describe('for a maintainer', () => {
    setupBeforeEach(async () => {
      await mountWorkItemPage();
    });

    describe('opening the decision log', () => {
      beforeEach(async () => {
        await waitAndClick(findHeaderButton);
        await waitForElement(findEmptyState);
      });

      it('shows the New decision button', () => {
        expect(findNewDecisionButton()).not.toBe(null);
      });
    });
  });

  describe('for a reporter in an archived project', () => {
    setupBeforeEach(async () => {
      setQueryVariant(workItemDecisions).archivedReporter();
      await mountWorkItemPage();
    });

    describe('opening the decision log', () => {
      beforeEach(async () => {
        await waitAndClick(findHeaderButton);
        await waitForElement(findDecisionCount);
      });

      it('lists the decisions', () => {
        expect(findDecisionItems()).toHaveLength(1);
      });

      it('hides the New decision button', () => {
        expect(findNewDecisionButton()).toBe(null);
      });
    });
  });
});
