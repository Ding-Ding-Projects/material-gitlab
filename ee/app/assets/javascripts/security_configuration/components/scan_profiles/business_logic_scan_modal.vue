<script>
import { GlModal } from '@gitlab/ui';
import { s__, __ } from '~/locale';

export default {
  name: 'BusinessLogicScanModal',
  components: { GlModal },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    estimate: {
      type: Object,
      required: false,
      default: null,
    },
  },
  emits: ['confirm', 'cancel'],
  computed: {
    estimateText() {
      return this.estimate?.state === 'RANGE'
        ? this.estimate.label
        : s__('ScanProfiles|No estimate is available for the selected model and effort yet.');
    },
    actionPrimary() {
      return { text: s__('ScanProfiles|Start scan'), attributes: { variant: 'confirm' } };
    },
    actionCancel() {
      return { text: __('Cancel') };
    },
  },
};
</script>

<template>
  <gl-modal
    modal-id="business-logic-scan-modal"
    :visible="visible"
    :title="s__('ScanProfiles|Scan the whole repository now?')"
    :action-primary="actionPrimary"
    :action-cancel="actionCancel"
    @primary="$emit('confirm')"
    @hidden="$emit('cancel')"
  >
    <p>
      {{
        s__(
          'ScanProfiles|This starts one Business Logic scan of the whole default branch. It runs once and is not repeated automatically.',
        )
      }}
    </p>
    <p class="gl-font-bold" data-testid="scan-estimate">{{ estimateText }}</p>
    <p class="gl-mb-0 gl-text-subtle">
      {{ s__('ScanProfiles|The scan uses the AI model set in your GitLab Duo model settings.') }}
      {{ s__('ScanProfiles|The scan uses GitLab Credits from your subscription.') }}
    </p>
  </gl-modal>
</template>
