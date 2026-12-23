import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createDefaultClient from '~/lib/graphql';
import SecurityPoliciesListApp from './components/policies/app.vue';
import { buildFeatures } from './features';
import SecurityPolicyNamespaceLoader from './components/shared/security_policy_namespace_loader.vue';
import {
  MAX_SCAN_EXECUTION_ACTION_COUNT,
  MAX_SCAN_EXECUTION_POLICY_SCHEDULED_RULES_COUNT,
} from './constants';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export default (el, namespaceType) => {
  if (!el) return null;

  const {
    accessTokens,
    emptyFilterSvgPath,
    emptyListSvgPath,
    documentationPath,
    newPolicyPath,
    namespacePath,
    policyProjectLinked,
    policyYamlMissing,
    policyYamlHasSyntaxErrors,
    maxScanExecutionPolicyActions,
    maxScanExecutionPolicySchedules,
  } = el.dataset;

  let parsedAccessTokens;

  try {
    parsedAccessTokens = JSON.parse(accessTokens);
  } catch {
    parsedAccessTokens = [];
  }

  const count = parseInt(maxScanExecutionPolicyActions, 10);
  const parsedMaxScanExecutionPolicyActions = Number.isNaN(count)
    ? MAX_SCAN_EXECUTION_ACTION_COUNT
    : count;

  const parsedMaxScanExecutionPolicySchedules = parseInt(maxScanExecutionPolicySchedules, 10);
  const sanitizedMaxScanExecutionPolicySchedules = Number.isNaN(
    parsedMaxScanExecutionPolicySchedules,
  )
    ? MAX_SCAN_EXECUTION_POLICY_SCHEDULED_RULES_COUNT
    : parsedMaxScanExecutionPolicySchedules;

  // Until mount props feed `features` (https://gitlab.com/groups/gitlab-org/-/work_items/25099).
  const features = buildFeatures(gon.features);

  return initVueApp({
    apolloProvider,
    el,
    name: 'PoliciesAppRoot',
    provide: {
      features,
      availableAccessTokens: parsedAccessTokens,
      dependencyFirewallPackageVersionEnabled: features.dependency_firewall_package_version,
      dependencyFirewallAgeRuleEnabled: features.dependency_firewall_age_rule,
      dependencyFirewallFallbackBehaviorEnabled: features.dependency_firewall_fallback_behavior,
      documentationPath,
      newPolicyPath,
      emptyFilterSvgPath,
      emptyListSvgPath,
      namespacePath,
      namespaceType,
      policyProjectLinked: parseBoolean(policyProjectLinked),
      policyYamlMissing,
      policyYamlHasSyntaxErrors,
      rootNamespacePath: namespacePath.split('/')[0],
      maxScanExecutionPolicyActions: parsedMaxScanExecutionPolicyActions,
      maxScanExecutionPolicySchedules: sanitizedMaxScanExecutionPolicySchedules,
    },
    component: SecurityPolicyNamespaceLoader,
    props: { app: SecurityPoliciesListApp },
  });
};
