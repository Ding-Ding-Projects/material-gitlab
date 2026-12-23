<script>
import { GlSprintf } from '@gitlab/ui';
import { s__ } from '~/locale';
import {
  DEPENDENCY_FIREWALL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE_HEADER,
} from 'ee/security_orchestration/components/constants';
import { fromYaml } from 'ee/security_orchestration/components/utils';
import { SUMMARY_TITLE } from 'ee/security_orchestration/components/policy_drawer/constants';
import {
  ENFORCEMENT_WARN,
  FALLBACK_ACTION_OPTIONS,
  FALLBACK_EVALUATION_FAILED,
  RULE_TYPE_AGE,
} from 'ee/security_orchestration/components/policy_editor/dependency_firewall/constants';
import {
  getFallbackBehavior,
  getReadFallbackCases,
} from 'ee/security_orchestration/components/policy_editor/dependency_firewall/utils';
import DenyAllowViewList from 'ee/security_orchestration/components/policy_drawer/scan_result/deny_allow_view_list.vue';
import DrawerLayout from '../drawer_layout.vue';
import InfoRow from '../info_row.vue';
import PackageVersionViewList from './package_version_view_list.vue';
import { humanizeRules } from './utils';

const ENFORCEMENT_TYPE_LABELS = {
  enforced: s__('SecurityOrchestration|Enforced'),
  warn: s__('SecurityOrchestration|Advisory'),
};

export default {
  name: 'DependencyFirewallDetailsDrawer',
  i18n: {
    policyType: DEPENDENCY_FIREWALL_POLICY_TYPE_HEADER,
    summary: SUMMARY_TITLE,
  },
  components: {
    GlSprintf,
    DrawerLayout,
    DenyAllowViewList,
    InfoRow,
    PackageVersionViewList,
  },
  inject: {
    dependencyFirewallPackageVersionEnabled: { default: false },
    dependencyFirewallAgeRuleEnabled: { default: false },
    dependencyFirewallFallbackBehaviorEnabled: { default: false },
  },
  props: {
    policy: {
      type: Object,
      required: true,
    },
  },
  computed: {
    parsedYaml() {
      return fromYaml({
        manifest: this.policy.yaml,
        type: DEPENDENCY_FIREWALL_POLICY_TYPE,
      });
    },
    hasValidYaml() {
      return this.parsedYaml && Object.keys(this.parsedYaml).length > 0;
    },
    description() {
      return this.parsedYaml?.description || '';
    },
    enforcementTypeLabel() {
      return ENFORCEMENT_TYPE_LABELS[this.parsedYaml?.enforcement_type] || '';
    },
    rules() {
      return humanizeRules(this.parsedYaml?.rules || [], {
        packageVersionEnabled: this.dependencyFirewallPackageVersionEnabled,
        ageRuleEnabled: this.dependencyFirewallAgeRuleEnabled,
      });
    },
    fallbackCases() {
      const fallbackBehavior = getFallbackBehavior(this.parsedYaml);

      return getReadFallbackCases(this.parsedYaml).map(({ key, label, defaultAction }) => {
        const action = fallbackBehavior[key] ?? defaultAction;

        return { key, label, action, isDefault: action === defaultAction };
      });
    },
    listedFallbackCases() {
      return this.fallbackCases.filter(
        ({ key, isDefault }) => !isDefault || key === FALLBACK_EVALUATION_FAILED,
      );
    },
    hasRestrictedAgeUnknown() {
      const hasAgeRule = (this.parsedYaml?.rules || []).some(({ type }) => type === RULE_TYPE_AGE);
      const { age_unknown: ageUnknown = 'allow' } = getFallbackBehavior(this.parsedYaml);

      return hasAgeRule && ageUnknown !== 'allow';
    },
    showEverythingElse() {
      return (
        this.listedFallbackCases.length < this.fallbackCases.length && !this.hasRestrictedAgeUnknown
      );
    },
    showWarnOnlyNote() {
      return (
        this.parsedYaml?.enforcement_type === ENFORCEMENT_WARN &&
        this.listedFallbackCases.some(({ action }) => action === 'block')
      );
    },
    policyScope() {
      return this.policy?.policyScope;
    },
  },
  methods: {
    actionText(action) {
      return FALLBACK_ACTION_OPTIONS.find(({ value }) => value === action)?.text ?? action;
    },
  },
};
</script>

<template>
  <drawer-layout
    key="dependency_firewall_policy"
    :description="description"
    :policy="policy"
    :policy-scope="policyScope"
    :type="$options.i18n.policyType"
  >
    <template v-if="hasValidYaml" #summary>
      <info-row
        v-if="enforcementTypeLabel"
        data-testid="enforcement-type"
        :label="s__('SecurityOrchestration|Enforcement type')"
      >
        {{ enforcementTypeLabel }}
      </info-row>

      <info-row data-testid="policy-summary" :label="$options.i18n.summary">
        <p v-if="!rules.length" data-testid="no-rules-message">
          {{ s__('SecurityOrchestration|No rules defined for this policy.') }}
        </p>

        <template v-else>
          <template v-for="rule in rules">
            <p
              v-if="rule.subheader"
              :key="`${rule.key}-subheader`"
              class="gl-mb-0 gl-mt-2 gl-block"
              data-testid="rules-subheader"
            >
              {{ rule.subheader }}
            </p>

            <deny-allow-view-list
              v-if="rule.items && rule.items.length"
              :key="`${rule.key}-items`"
              class="gl-mt-4"
              data-testid="rule"
              :is-denied="rule.isDenied"
              :items="rule.items"
            />

            <ul
              v-else-if="rule.criteriaList && rule.criteriaList.length"
              :key="`${rule.key}-criteria`"
              class="gl-m-0 gl-mt-4"
              data-testid="rule"
            >
              <li v-for="(criteria, idx) in rule.criteriaList" :key="idx">{{ criteria }}</li>
            </ul>

            <package-version-view-list
              v-if="rule.deniedPackages && rule.deniedPackages.length"
              :key="`${rule.key}-denied-packages`"
              class="gl-mt-4"
              data-testid="rule"
              is-denied
              :items="rule.deniedPackages"
            />

            <package-version-view-list
              v-if="rule.allowedPackages && rule.allowedPackages.length"
              :key="`${rule.key}-allowed-packages`"
              class="gl-mt-4"
              data-testid="rule"
              :items="rule.allowedPackages"
            />
          </template>
        </template>
      </info-row>

      <info-row
        v-if="dependencyFirewallFallbackBehaviorEnabled"
        data-testid="fallback-behavior"
        :label="s__('SecurityOrchestration|When data is unavailable')"
      >
        <span
          v-for="{ key, label, action, isDefault } in listedFallbackCases"
          :key="key"
          class="gl-mb-3 gl-block"
          data-testid="fallback-case"
        >
          <span class="gl-block gl-font-bold">{{ label }}</span>
          <span class="gl-block">
            <gl-sprintf
              v-if="isDefault"
              :message="s__('SecurityOrchestration|%{action} %{subtleStart}(default)%{subtleEnd}')"
            >
              <template #action>{{ actionText(action) }}</template>
              <template #subtle="{ content }">
                <span class="gl-text-subtle">{{ content }}</span>
              </template>
            </gl-sprintf>
            <template v-else>{{ actionText(action) }}</template>
          </span>
        </span>
        <span v-if="showEverythingElse" class="gl-mb-3 gl-block" data-testid="fallback-case">
          <span class="gl-block gl-font-bold">{{
            s__('SecurityOrchestration|Everything else')
          }}</span>
          <span class="gl-block">{{ actionText('allow') }}</span>
        </span>
        <span v-if="showWarnOnlyNote" class="gl-block gl-text-subtle" data-testid="warn-only-note">
          {{ s__('SecurityOrchestration|This policy only warns, so Block warns too.') }}
        </span>
      </info-row>
    </template>
  </drawer-layout>
</template>
