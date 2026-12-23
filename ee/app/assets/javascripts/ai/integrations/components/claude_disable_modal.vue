<script>
import { GlAlert, GlModal } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { __, s__ } from '~/locale';
import disableClaudeIntegrationMutation from '../graphql/disable_claude_integration.mutation.graphql';

export default {
  name: 'ClaudeDisableModal',
  components: {
    GlAlert,
    GlModal,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    visible: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['change', 'disabled', 'hidden'],
  data() {
    return {
      isSubmitting: false,
      hasError: false,
    };
  },
  computed: {
    primaryAction() {
      return {
        text: s__('AiGovernance|Disable integration'),
        attributes: { variant: 'danger', loading: this.isSubmitting },
      };
    },
    cancelAction() {
      return { text: __('Cancel'), attributes: { disabled: this.isSubmitting } };
    },
  },
  methods: {
    async disable() {
      if (this.isSubmitting) return;

      this.isSubmitting = true;
      this.hasError = false;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: disableClaudeIntegrationMutation,
          variables: { groupPath: this.groupFullPath },
        });
        const payload = data?.claudeIntegrationDisable;

        if (!payload || payload.errors?.length) {
          this.fail();
          return;
        }

        // Stays loading until the host closes the modal or leaves the page.
        this.$emit('disabled');
      } catch (error) {
        Sentry.captureException(error);
        this.fail();
      }
    },
    async fail() {
      this.isSubmitting = false;
      this.hasError = true;

      // Loading disabled the button that had the focus.
      await this.$nextTick();
      this.$refs.error?.focus();
    },
    // A request that is under way cannot be taken back, so only the host may close the modal.
    keepOpenWhileSubmitting(event) {
      if (this.isSubmitting && event.trigger) event.preventDefault();
    },
    reset() {
      this.isSubmitting = false;
      this.hasError = false;
      this.$emit('hidden');
    },
  },
};
</script>

<template>
  <gl-modal
    :visible="visible"
    modal-id="claude-disable-modal"
    :title="s__('AiGovernance|Disable the Claude integration?')"
    :action-primary="primaryAction"
    :action-cancel="cancelAction"
    size="sm"
    @primary.prevent="disable"
    @change="$emit('change', $event)"
    @hide="keepOpenWhileSubmitting"
    @hidden="reset"
  >
    {{
      s__(
        'AiGovernance|Claude can no longer work in this group. Members stay connected, and your setup is kept, so you can enable Claude again later.',
      )
    }}
    <gl-alert
      v-if="hasError"
      ref="error"
      variant="danger"
      :dismissible="false"
      class="gl-mt-4"
      data-testid="claude-disable-modal-error"
    >
      {{ s__('AiGovernance|Could not disable Claude. Try again.') }}
    </gl-alert>
  </gl-modal>
</template>
