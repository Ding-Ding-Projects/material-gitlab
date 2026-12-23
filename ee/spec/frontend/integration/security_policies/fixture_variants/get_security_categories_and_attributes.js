import { defineFixtureVariants, setFixtureErrors } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_security_categories_and_attributes.query.graphql.json';

export default defineFixtureVariants({
  query: 'getSecurityCategoriesAndAttributes',
  variants: {
    BASE: base,
    GRAPHQL_ERROR: setFixtureErrors(base, ['Synthetic security categories error']),
  },
});
