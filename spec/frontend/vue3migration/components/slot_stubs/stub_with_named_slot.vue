<script>
export default {
  name: 'StubWithNamedSlot',
};
</script>
<template>
  <div>
    <slot />
    <div class="help-section">
      <slot name="help" />
    </div>
  </div>
</template>
