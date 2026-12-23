<script>
import { GlFormTextarea } from '@gitlab/ui';

import ParameterFormGroup from './parameter_form_group.vue';

export default {
  name: 'UsersWithId',
  components: {
    ParameterFormGroup,
    GlFormTextarea,
  },
  props: {
    strategy: {
      required: true,
      type: Object,
    },
  },
  emits: ['change'],
  computed: {
    userIds() {
      return this.strategy?.parameters?.userIds ?? '';
    },
  },
  methods: {
    onUserIdsChange(value) {
      this.$emit('change', {
        parameters: {
          userIds: value,
        },
      });
    },
  },
};
</script>
<template>
  <parameter-form-group
    :label="s__('FeatureFlag|User IDs')"
    :description="__('Enter one or more user ID separated by commas')"
  >
    <template #default="{ inputId }">
      <gl-form-textarea :id="inputId" :value="userIds" no-resize @input="onUserIdsChange" />
    </template>
  </parameter-form-group>
</template>
