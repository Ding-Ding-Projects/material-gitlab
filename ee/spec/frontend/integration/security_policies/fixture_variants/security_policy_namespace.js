import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/security_policy_namespace.query.graphql.json';

export default defineFixtureVariants({
  query: 'securityPolicyNamespace',
  variants: {
    BASE: base,
    // A group designated as the compliance and security policy (CSP) group.
    CSP: setFixtureData(base, { path: 'namespace.designatedAsCsp' }, true),
    // A group with no policy project assigned yet.
    NO_POLICY_PROJECT: setFixtureData(base, { path: 'namespace.securityPolicyProject' }, null),
  },
});
