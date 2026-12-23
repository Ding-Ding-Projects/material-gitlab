import { setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { getText, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import securityPolicyNamespace from '../fixture_variants/security_policy_namespace';
import projectSecurityPolicyNamespace from '../fixture_variants/project_security_policy_namespace';
import securityPolicyPermissions from '../fixture_variants/security_policy_permissions';
import {
  GROUP_PATH,
  PROJECT_PATH,
  findPolicyRows,
  mountPoliciesList,
  mountPolicyEditor,
} from '../test_setup';

// GraphQL returns no policy project when the user cannot read the linked one; the list
// still knows the namespace is linked from the server-rendered `policyProjectLinked`.
describe.each`
  fullPath        | namespace    | namespaceVariants
  ${PROJECT_PATH} | ${'project'} | ${projectSecurityPolicyNamespace}
  ${GROUP_PATH}   | ${'group'}   | ${securityPolicyNamespace}
`(
  'Policy list for a $namespace linked to an unreadable policy project',
  ({ fullPath, namespace, namespaceVariants }) => {
    // A user who can see the list but cannot change the link, so the header would offer
    // "View policy project" for a readable project.
    setupBeforeEach(async () => {
      setQueryVariant(namespaceVariants).noPolicyProject();
      setQueryVariant(securityPolicyPermissions).readOnly();
      mountPoliciesList({ fullPath });

      await waitForAssertion(() => {
        expect(findPolicyRows()).not.toHaveLength(0);
      });
    });

    it('says the namespace is linked and offers no link to the policy project', () => {
      expect(getText(screen.queryByTestId('unreadable-policy-project-alert'))).toBe(
        `This ${namespace} is linked to a security policy project that you do not have access to. Its policies are still enforced.`,
      );
      expect(screen.queryByTestId('view-project-policy-button')).toBe(null);
    });
  },
);

describe('Policy editor for a project linked to an unreadable policy project', () => {
  setupBeforeEach(async () => {
    setQueryVariant(projectSecurityPolicyNamespace).noPolicyProject();
    mountPolicyEditor({ fullPath: PROJECT_PATH, policy: null });
    await waitForElement(() => screen.queryByTestId('unreadable-policy-project-alert'));
  });

  it('explains that policies cannot be saved', () => {
    expect(getText(screen.queryByTestId('unreadable-policy-project-alert'))).toBe(
      'You cannot save policies because you do not have access to the linked security policy project.',
    );
  });
});
