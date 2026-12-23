<script>
import { GlAlert, GlCard, GlSegmentedControl } from '@gitlab/ui';
import { isPlainObject, kebabCase } from 'lodash-es';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import FieldRow from '../components/field_row.vue';
import { ENFORCEMENT_WARN, FALLBACK_ACTION_OPTIONS } from '../constants';
import { getFallbackBehavior, getVisibleFallbackCases } from '../utils';

export default {
  name: 'FallbackBehaviorSettings',
  FALLBACK_ACTION_OPTIONS,
  components: { GlAlert, GlCard, GlSegmentedControl, FieldRow, HelpPopover },
  props: {
    policy: {
      type: Object,
      required: true,
    },
    enforcementType: {
      type: String,
      required: true,
    },
  },
  emits: ['update-property', 'remove-property'],
  computed: {
    fallbackBehavior() {
      return getFallbackBehavior(this.policy);
    },
    cases() {
      return getVisibleFallbackCases(this.policy).map((fallbackCase) => {
        const { key, help, defaultAction } = fallbackCase;
        const isSet = key in this.fallbackBehavior;

        return {
          ...fallbackCase,
          id: `fallback-behavior-${kebabCase(key)}`,
          isInvalid:
            isSet &&
            !FALLBACK_ACTION_OPTIONS.some(({ value }) => value === this.fallbackBehavior[key]),
          selectedAction: String(isSet ? this.fallbackBehavior[key] : defaultAction),
          helpOptions: { content: help },
        };
      });
    },
    hasNonMapValue() {
      const { fallback_behavior: fallbackBehavior } = this.policy;

      return fallbackBehavior !== undefined && !isPlainObject(fallbackBehavior);
    },
    hasInvalidAction() {
      return this.hasNonMapValue || this.cases.some(({ isInvalid }) => isInvalid);
    },
    isWarnOnly() {
      return this.enforcementType === ENFORCEMENT_WARN;
    },
  },
  methods: {
    updateAction({ key, defaultAction, selectedAction }, action) {
      if (!this.hasInvalidAction && action === selectedAction) return;

      const { [key]: previousAction, ...otherActions } = this.fallbackBehavior;
      const updated =
        action === defaultAction ? otherActions : { ...this.fallbackBehavior, [key]: action };

      if (Object.keys(updated).length) {
        this.$emit('update-property', 'fallback_behavior', updated);
      } else {
        this.$emit('remove-property', 'fallback_behavior');
      }
    },
  },
};
</script>

<template>
  <gl-card>
    <template #header>
      <h4 class="gl-m-0 gl-text-base">
        {{ s__('SecurityOrchestration|When data is unavailable') }}
      </h4>
    </template>

    <gl-alert
      v-if="hasNonMapValue"
      variant="danger"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="fallback-behavior-error"
    >
      {{
        s__(
          "SecurityOrchestration|The fallback behavior in the YAML isn't valid. Select an option to replace it.",
        )
      }}
    </gl-alert>

    <field-row
      v-for="(fallbackCase, index) in cases"
      :key="fallbackCase.key"
      :label="fallbackCase.label"
      :label-id="`${fallbackCase.id}-label`"
      :last="index === cases.length - 1"
      wide-label
      :data-testid="fallbackCase.id"
    >
      <template #label-suffix>
        <help-popover
          icon="information-o"
          class="gl-ml-2"
          trigger-class="!gl-text-subtle"
          :aria-label="fallbackCase.helpLabel"
          :options="fallbackCase.helpOptions"
          :data-testid="`${fallbackCase.id}-help`"
        />
      </template>
      <gl-segmented-control
        :value="fallbackCase.selectedAction"
        :options="$options.FALLBACK_ACTION_OPTIONS"
        :aria-labelledby="`${fallbackCase.id}-label`"
        :aria-describedby="fallbackCase.isInvalid ? `${fallbackCase.id}-error` : null"
        @input="updateAction(fallbackCase, $event)"
      />
      <p
        v-if="fallbackCase.isInvalid"
        :id="`${fallbackCase.id}-error`"
        role="alert"
        class="gl-mb-0 gl-mt-2 gl-text-danger"
        :data-testid="`${fallbackCase.id}-error`"
      >
        {{ s__("SecurityOrchestration|This value isn't valid. Select Allow, Warn, or Block.") }}
      </p>
    </field-row>

    <p v-if="isWarnOnly" class="gl-mb-0 gl-mt-5 gl-text-subtle" data-testid="warn-only-note">
      {{ s__('SecurityOrchestration|This policy only warns, so Block warns too.') }}
    </p>
  </gl-card>
</template>
