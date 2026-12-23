<script>
import { GlTooltipDirective, GlButton } from '@gitlab/ui';

/**
 * Renders the external url link in environments table.
 */
export default {
  name: 'EnvironmentExternalUrl',
  components: {
    GlButton,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    externalUrl: {
      type: String,
      required: true,
    },
  },
};
</script>
<template>
  <gl-button
    v-gl-tooltip
    :title="s__('Environments|Open live environment')"
    :aria-label="s__('Environments|Open live environment (opens in a new tab)')"
    :href="externalUrl"
    is-unsafe-link
    class="external-url"
    target="_blank"
    icon="external-link"
    rel="noopener noreferrer nofollow"
  >
    {{ s__('Environments|Open') }}
  </gl-button>
</template>
