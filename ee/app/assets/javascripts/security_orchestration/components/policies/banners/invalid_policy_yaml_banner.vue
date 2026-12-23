<script>
import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';

export default {
  name: 'InvalidPolicyYamlBanner',
  components: {
    GlAlert,
    GlLink,
    GlSprintf,
  },
  inject: ['assignedPolicyProject'],
  computed: {
    policyYamlPath() {
      return this.assignedPolicyProject?.policyYamlPath;
    },
  },
};
</script>

<template>
  <gl-alert
    variant="danger"
    :title="s__('SecurityOrchestration|policy.yml file has syntax errors')"
    class="gl-mb-5"
    :dismissible="false"
  >
    <gl-sprintf
      :message="
        s__(
          'SecurityOrchestration|Security policies cannot be enforced due to invalid YAML syntax in the linked security policy project\'s %{linkStart}policy.yml%{linkEnd}.',
        )
      "
    >
      <template #link="{ content }">
        <gl-link v-if="policyYamlPath" :href="policyYamlPath" target="_blank">{{
          content
        }}</gl-link>
        <template v-else>{{ content }}</template>
      </template>
    </gl-sprintf>
  </gl-alert>
</template>
