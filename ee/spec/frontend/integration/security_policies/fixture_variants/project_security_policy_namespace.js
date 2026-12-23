import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/project_security_policy_namespace.query.graphql.json';

export default defineFixtureVariants({
  query: 'projectSecurityPolicyNamespace',
  variants: {
    BASE: base,
    // A project with no policy project assigned yet, so the first save creates one.
    NO_POLICY_PROJECT: setFixtureData(base, { path: 'namespace.securityPolicyProject' }, null),
  },
});
