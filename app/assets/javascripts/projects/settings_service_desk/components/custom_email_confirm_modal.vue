<script>
import { GlModal, GlSprintf } from '@gitlab/ui';
import { s__ } from '~/locale';

export default {
  name: 'CustomEmailConfirmModal',
  components: {
    GlModal,
    GlSprintf,
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    customEmail: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['cancel', 'remove'],
  computed: {
    primaryButtonAttributes() {
      return {
        text: s__('ServiceDesk|Reset custom email'),
        attributes: {
          variant: 'danger',
        },
      };
    },
    cancelButtonAttributes() {
      return {
        text: s__('ServiceDesk|Keep custom email'),
      };
    },
  },
};
</script>

<template>
  <gl-modal
    modal-id="custom-email-confirm-modal"
    :title="s__('ServiceDesk|Reset custom email address and delete credentials')"
    :action-primary="primaryButtonAttributes"
    :action-cancel="cancelButtonAttributes"
    :visible="visible"
    @primary="$emit('remove')"
    @canceled="$emit('cancel')"
    @hidden="$emit('cancel')"
  >
    <p>
      <gl-sprintf
        :message="
          s__(
            'ServiceDesk|You are about to %{strongStart}disable the custom email address%{strongEnd} %{customEmail} %{strongStart}and delete its credentials%{strongEnd}.',
          )
        "
      >
        <template #strong="{ content }">
          <strong>{{ content }}</strong>
        </template>
        <template #customEmail>
          <code>{{ customEmail }}</code>
        </template>
      </gl-sprintf>
    </p>
    <p>
      {{
        s__(
          "ServiceDesk|To use a custom email address for this Service Desk, you'll need to configure and verify an email address again.",
        )
      }}
    </p>
  </gl-modal>
</template>
