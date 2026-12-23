import workItemDecisionsBase from 'test_fixtures/graphql/work_items/integration/work_item_decisions.query.graphql.json';
import workItemDecisionsArchivedReporter from 'test_fixtures/graphql/work_items/integration/work_item_decisions_archived_reporter.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'workItemDecisions',
  variants: {
    BASE: workItemDecisionsBase,
    ARCHIVED_REPORTER: workItemDecisionsArchivedReporter,
  },
});
