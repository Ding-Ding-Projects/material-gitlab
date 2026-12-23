import { parseBoolean } from '@gitlab/frontend-utils';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import apolloProvider from 'ee/vue_shared/security_configuration/graphql/provider';
import App from './components/policy_editor/app.vue';
import { buildFeatures } from './features';
import SecurityPolicyNamespaceLoader from './components/shared/security_policy_namespace_loader.vue';

export default (el, namespaceType) => {
  if (!el) return null;

  const {
    accessTokens,
    enabledExperiments,
    globalGroupApproversEnabled,
    namespaceId,
    namespacePath,
    policyEditorEnabled,
    policyProjectLinked,
    policiesPath,
    policy,
    policyEditorEmptyStateSvgPath,
    policyType,
    roleApproverTypes,
    scanPolicyDocumentationPath,
    softwareLicenses,
    timezones,
  } = el.dataset;

  let parsedSoftwareLicenses;
  let parsedTimezones;
  let parsedAccessTokens;

  try {
    parsedSoftwareLicenses = JSON.parse(softwareLicenses).map((license) => {
      return { value: license, text: license };
    });
  } catch {
    parsedSoftwareLicenses = [];
  }

  try {
    parsedTimezones = JSON.parse(timezones);
  } catch {
    parsedTimezones = [];
  }

  try {
    parsedAccessTokens = JSON.parse(accessTokens);
  } catch {
    parsedAccessTokens = [];
  }

  return initVueApp({
    el,
    apolloProvider,
    provide: {
      // Until mount props feed `features` (https://gitlab.com/groups/gitlab-org/-/work_items/25099).
      features: buildFeatures(gon.features),
      availableAccessTokens: parsedAccessTokens,
      enabledExperiments,
      globalGroupApproversEnabled: parseBoolean(globalGroupApproversEnabled),
      namespaceId,
      namespacePath,
      namespaceType,
      policyEditorEmptyStateSvgPath,
      policyEditorEnabled: parseBoolean(policyEditorEnabled),
      policyProjectLinked: parseBoolean(policyProjectLinked),
      policiesPath,
      roleApproverTypes: JSON.parse(roleApproverTypes),
      rootNamespacePath: namespacePath.split('/')[0],
      scanPolicyDocumentationPath,
      parsedSoftwareLicenses,
      timezones: parsedTimezones,
      existingPolicy: policy ? { type: policyType, ...JSON.parse(policy) } : undefined,
    },
    component: SecurityPolicyNamespaceLoader,
    props: { app: App },
  });
};
