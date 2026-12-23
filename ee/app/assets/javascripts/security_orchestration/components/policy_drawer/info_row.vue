<script>
export default {
  name: 'InfoRow',
  props: {
    label: {
      type: String,
      required: true,
    },
  },
};
</script>

<template>
  <div>
    <h3 class="gl-heading-scale-300 gl-mt-6 gl-text-default" data-testid="label">{{ label }}</h3>
    <p class="gl-text-default" data-testid="content"><slot /></p>
  </div>
</template>
