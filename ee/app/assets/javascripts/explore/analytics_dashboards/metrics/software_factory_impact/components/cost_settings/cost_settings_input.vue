<script>
import {
  GlBadge,
  GlButton,
  GlFormGroup,
  GlFormInput,
  GlFormInputGroup,
  GlInputGroupText,
  GlLoadingIcon,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import {
  BADGE_VARIANT_DEFAULT,
  BADGE_VARIANT_SUGGESTION,
  COST_INPUT_MODE_NO_REFERENCE,
  COST_INPUT_MODE_PLACEHOLDER_DEFAULT,
  COST_INPUT_MODE_PREFILLED,
  COST_INPUT_MODE_SUGGESTION,
  COST_INPUT_MODES,
  COST_INPUT_TYPE_CURRENCY,
  COST_INPUT_TYPE_NUMBER,
  COST_INPUT_TYPES,
  CURRENCY_SYMBOL,
  DEFAULT_PRECISION,
} from './constants';
import { formatCostAmount } from './utils';

export default {
  name: 'CostSettingsInput',
  components: {
    GlBadge,
    GlButton,
    GlFormGroup,
    GlFormInput,
    GlFormInputGroup,
    GlInputGroupText,
    GlLoadingIcon,
  },
  props: {
    /** v-model. `null` means the reference in prefilled and placeholder default modes. */
    value: {
      type: Number,
      required: false,
      default: null,
    },
    /** Suggestion mode only: the form owns this flag, and the input only shows it as a badge. */
    usesReference: {
      type: Boolean,
      required: false,
      default: false,
    },
    label: {
      type: String,
      required: true,
    },
    description: {
      type: String,
      required: false,
      default: '',
    },
    type: {
      type: String,
      required: false,
      default: COST_INPUT_TYPE_NUMBER,
      validator: (type) => COST_INPUT_TYPES.includes(type),
    },
    mode: {
      type: String,
      required: false,
      default: COST_INPUT_MODE_NO_REFERENCE,
      validator: (mode) => COST_INPUT_MODES.includes(mode),
    },
    /** `{ value, badgeText, actionText, actionAriaLabel?, badgeVariant? }` */
    reference: {
      type: Object,
      required: false,
      default: null,
    },
    referenceLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    referenceLoadingLabel: {
      type: String,
      required: false,
      default: undefined,
    },
    invalidFeedback: {
      type: String,
      required: false,
      default: '',
    },
    min: {
      type: Number,
      required: false,
      default: undefined,
    },
    precision: {
      type: Number,
      required: false,
      default: DEFAULT_PRECISION,
    },
  },
  emits: ['input', 'apply-reference'],
  data() {
    return {
      uid: uniqueId('cost-settings-input-'),
      inputValue: '',
    };
  },
  computed: {
    isPrefilled() {
      return this.mode === COST_INPUT_MODE_PREFILLED;
    },
    isPlaceholderDefault() {
      return this.mode === COST_INPUT_MODE_PLACEHOLDER_DEFAULT;
    },
    isSuggestion() {
      return this.mode === COST_INPUT_MODE_SUGGESTION;
    },
    currencySymbol() {
      return CURRENCY_SYMBOL;
    },
    isCurrency() {
      return this.type === COST_INPUT_TYPE_CURRENCY;
    },
    step() {
      return 1 / 10 ** this.precision;
    },
    isUsingReference() {
      return this.isSuggestion ? this.usesReference : this.value === null;
    },
    displayAmount() {
      if (this.isPrefilled) return this.value ?? this.reference?.value;
      if (this.isPlaceholderDefault && this.isUsingReference) return null;
      return this.value;
    },
    displayText() {
      return this.formatAmount(this.displayAmount);
    },
    placeholder() {
      return this.isPlaceholderDefault ? this.formatAmount(this.reference?.value) : '';
    },
    showBadge() {
      if (this.referenceLoading || !this.reference?.badgeText) return false;
      if (this.isPrefilled || this.isPlaceholderDefault || this.isSuggestion) {
        return this.isUsingReference;
      }
      return false;
    },
    badgeVariant() {
      return (
        this.reference?.badgeVariant ||
        (this.isSuggestion ? BADGE_VARIANT_SUGGESTION : BADGE_VARIANT_DEFAULT)
      );
    },
    showAction() {
      if (this.referenceLoading) return false;
      if (this.isPrefilled) return Boolean(this.reference);
      return this.isSuggestion && Boolean(this.reference) && !this.isUsingReference;
    },
    actionDisabled() {
      return this.isPrefilled && this.isUsingReference;
    },
    stateText() {
      return this.showBadge ? this.reference.badgeText : '';
    },
    inputId() {
      return this.elementId('input');
    },
    stateId() {
      return this.elementId('state');
    },
    groupId() {
      return this.elementId('group');
    },
    describedBy() {
      return (
        [
          this.description && this.elementId('group', 'description'),
          this.stateText && this.stateId,
          this.invalidFeedback && this.elementId('group', 'invalid-feedback'),
        ]
          .filter(Boolean)
          .join(' ') || undefined
      );
    },
    inputState() {
      return this.invalidFeedback ? false : null;
    },
  },
  watch: {
    displayText() {
      this.syncInput();
    },
    value(amount, previousAmount) {
      if (Number.isNaN(previousAmount)) this.syncInput();
    },
    referenceLoading(loading, wasLoading) {
      if (wasLoading && !loading) this.inputValue = this.displayText;
    },
  },
  created() {
    this.inputValue = this.displayText;
  },
  methods: {
    elementId(...parts) {
      return [this.uid, ...parts].join('-');
    },
    formatAmount(amount) {
      const formatted = formatCostAmount(amount, { precision: this.precision, type: this.type });

      // Keep rejected amounts visible without showing a different number from the model.
      return formatted !== '' && Number(formatted) !== amount ? String(amount) : formatted;
    },
    syncInput() {
      if (Number.isNaN(this.value)) return;

      const input = this.$refs.input?.$el;
      if (input?.validity.badInput) {
        // Reset the browser's invalid text even if the exposed value is already empty.
        if (this.displayText === '') input.value = '';
      } else if (input && input === input.ownerDocument.activeElement) {
        return;
      }
      this.inputValue = this.displayText;
    },
    onBlur({ target }) {
      if (!target.validity.badInput) this.inputValue = this.displayText;
    },
    onInput({ target }) {
      this.inputValue = target.value;
      const amount = !target.validity.badInput && target.value === '' ? null : target.valueAsNumber;

      this.$emit('input', amount);
    },
  },
};
</script>

<template>
  <gl-form-group
    :id="groupId"
    :label="label"
    :label-for="inputId"
    :description="description"
    :invalid-feedback="invalidFeedback"
    :state="inputState"
    data-testid="cost-settings-input"
  >
    <!-- Listen on the row because GlFormInput emits only the value, not the native input event. -->
    <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3" @input="onInput">
      <gl-form-input-group class="gl-form-input-md">
        <template v-if="isCurrency" #prepend>
          <gl-input-group-text>{{ currencySymbol }}</gl-input-group-text>
        </template>
        <gl-form-input
          :id="inputId"
          ref="input"
          :value="inputValue"
          type="number"
          :min="min"
          :step="step"
          :disabled="referenceLoading"
          :placeholder="placeholder"
          :state="inputState"
          :aria-describedby="describedBy"
          data-testid="cost-settings-input-field"
          @blur="onBlur"
        />
      </gl-form-input-group>

      <gl-loading-icon v-if="referenceLoading" size="sm" inline :label="referenceLoadingLabel" />
      <gl-badge v-if="showBadge" :variant="badgeVariant" data-testid="cost-settings-input-badge">
        {{ reference.badgeText }}
      </gl-badge>
      <gl-button
        v-if="showAction"
        :variant="isSuggestion ? 'link' : 'default'"
        :size="isSuggestion ? 'medium' : 'small'"
        :disabled="actionDisabled"
        :aria-label="reference.actionAriaLabel || reference.actionText"
        data-testid="cost-settings-input-action"
        @click="$emit('apply-reference')"
      >
        {{ reference.actionText }}
      </gl-button>
    </div>
    <span :id="stateId" class="gl-sr-only" data-testid="cost-settings-input-state">{{
      stateText
    }}</span>
  </gl-form-group>
</template>
