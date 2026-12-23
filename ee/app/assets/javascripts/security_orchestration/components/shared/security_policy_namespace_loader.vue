<script>
import { toRaw } from 'vue';
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { joinPaths } from '@gitlab/frontend-utils';
import { isProject } from 'ee/security_orchestration/components/utils';
import securityPolicyNamespaceQuery from '../../graphql/queries/security_policy_namespace.query.graphql';
import projectSecurityPolicyNamespaceQuery from '../../graphql/queries/project_security_policy_namespace.query.graphql';
import { scheduleQueryRetry } from '../../graphql/query_retry';

const POLICY_YAML_PATH = '.gitlab/security-policies/policy.yml';
// The backend commits policies to `default_branch_or_main` when the repository has no root ref.
const FALLBACK_BRANCH = 'main';

const toAssignedPolicyProject = (project) => {
  if (!project) return {};

  const { id, name, fullPath, webPath } = project;
  const rootRef = project.repository?.rootRef;

  if (!rootRef) return { id, name, fullPath, branch: FALLBACK_BRANCH };

  return {
    id,
    name,
    fullPath,
    branch: rootRef,
    policyYamlPath: joinPaths(webPath, '-', 'blob', rootRef, POLICY_YAML_PATH),
  };
};

// Provides the loaded values from its own `provide()`, which runs when it is created,
// so the app it renders can read them synchronously, also in `data()`.
const SecurityPolicyNamespaceProvider = {
  name: 'SecurityPolicyNamespaceProvider',
  provide() {
    return {
      assignedPolicyProject: this.assignedPolicyProject,
      designatedAsCsp: this.designatedAsCsp,
    };
  },
  props: {
    app: {
      type: Object,
      required: true,
    },
    assignedPolicyProject: {
      type: Object,
      required: true,
    },
    designatedAsCsp: {
      type: Boolean,
      required: true,
    },
  },
  render(h) {
    // The app is a component definition, which Vue must not make reactive.
    return h(toRaw(this.app));
  },
};

export default {
  name: 'SecurityPolicyNamespaceLoader',
  components: { GlAlert, GlLoadingIcon, SecurityPolicyNamespaceProvider },
  inject: {
    namespacePath: { default: '' },
    namespaceType: { default: '' },
    // Server-rendered because GraphQL has no field for the policy.yml state (list only), and
    // returns no project when the user cannot read the linked one (list and editor).
    policyProjectLinked: { default: false },
    policyYamlMissing: { default: undefined },
    policyYamlHasSyntaxErrors: { default: undefined },
  },
  props: {
    app: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      securityPolicyProject: null,
      designatedAsCsp: false,
      loaded: false,
      failed: false,
      retryCount: 0,
    };
  },
  apollo: {
    securityPolicyProject: {
      query() {
        return isProject(this.namespaceType)
          ? projectSecurityPolicyNamespaceQuery
          : securityPolicyNamespaceQuery;
      },
      variables() {
        return { fullPath: this.namespacePath };
      },
      update(data) {
        return data.namespace?.securityPolicyProject ?? null;
      },
      result({ data }) {
        if (!data) return;

        // Only groups can be the CSP, so the project document does not request the field.
        this.designatedAsCsp = Boolean(data.namespace?.designatedAsCsp);
        this.loaded = true;
        // Read once per page load: a later cache write must not refetch it.
        this.$apollo.queries.securityPolicyProject.stop();
      },
      error(error) {
        this.retryTimeout = scheduleQueryRetry({
          error,
          retryCount: this.retryCount,
          refetch: async () => {
            try {
              await this.$apollo.queries.securityPolicyProject.refetch();
            } catch {
              // A failed refetch also reaches this hook, which decides whether to retry again.
            }
          },
        });

        if (this.retryTimeout) {
          this.retryCount += 1;
        } else {
          this.failed = true;
        }
      },
    },
  },
  computed: {
    assignedPolicyProject() {
      const listFlags = Object.fromEntries(
        Object.entries({
          policyYamlMissing: this.policyYamlMissing,
          policyYamlHasSyntaxErrors: this.policyYamlHasSyntaxErrors,
        }).filter(([, value]) => value !== undefined),
      );

      const project = toAssignedPolicyProject(this.securityPolicyProject);
      const unreadable = !this.securityPolicyProject && this.policyProjectLinked;

      return { ...project, ...(unreadable ? { linkedButUnreadable: true } : {}), ...listFlags };
    },
  },
  beforeUnmount() {
    clearTimeout(this.retryTimeout);
  },
};
</script>

<template>
  <gl-alert v-if="failed" variant="danger" :dismissible="false">
    {{
      s__(
        'SecurityOrchestration|Could not load the security policy project. Reload the page to try again.',
      )
    }}
  </gl-alert>
  <security-policy-namespace-provider
    v-else-if="loaded"
    :app="app"
    :assigned-policy-project="assignedPolicyProject"
    :designated-as-csp="designatedAsCsp"
  />
  <gl-loading-icon v-else size="lg" />
</template>
