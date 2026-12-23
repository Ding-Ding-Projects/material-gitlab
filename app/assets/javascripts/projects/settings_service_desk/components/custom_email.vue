<script>
import { GlBadge, GlButton, GlSprintf, GlToggle } from '@gitlab/ui';
import { s__ } from '~/locale';

const RESET_PARAGRAPHS = {
  started: s__(
    'ServiceDesk|A verification email has been sent to a sub-address of your custom email address. This can take up to 30 minutes. The screen refreshes automatically.',
  ),
  failed: s__(
    'ServiceDesk|Please try again. Check email forwarding settings and credentials, and then restart verification.',
  ),
  finished: s__(
    'ServiceDesk|Or reset and connect a new custom email address to this Service Desk.',
  ),
};

const VERIFICATION_ERRORS = {
  smtp_host_issue: {
    label: s__('ServiceDesk|SMTP host issue'),
    description: s__(
      'ServiceDesk|A connection to the specified host could not be made or an SSL issue occurred.',
    ),
  },
  invalid_credentials: {
    label: s__('ServiceDesk|Invalid credentials'),
    description: s__(
      'ServiceDesk|The given credentials (username and password) were rejected by the SMTP server, or you need to explicitly set an authentication method.',
    ),
  },
  mail_not_received_within_timeframe: {
    label: s__('ServiceDesk|Verification email not received within timeframe'),
    description: s__(
      "ServiceDesk|The verification email wasn't received in time. There is a 30 minutes timeframe for verification emails to appear in your instance's Service Desk. Make sure that you have set up email forwarding correctly.",
    ),
  },
  incorrect_from: {
    label: s__('ServiceDesk|Incorrect From header'),
    description: s__(
      'ServiceDesk|Check your forwarding settings and make sure the original email sender remains in the From header.',
    ),
  },
  incorrect_token: {
    label: s__('ServiceDesk|Incorrect verification token'),
    description: s__(
      "ServiceDesk|The received email didn't contain the verification token that was sent to your email address.",
    ),
  },
  read_timeout: {
    label: s__('ServiceDesk|Read timeout'),
    description: s__('ServiceDesk|The SMTP server did not respond in time.'),
  },
  incorrect_forwarding_target: {
    label: s__('ServiceDesk|Incorrect forwarding target'),
    description: s__(
      'ServiceDesk|Forward all emails to the custom email address to %{incomingEmail}.',
    ),
  },
};

export default {
  name: 'CustomEmail',
  components: {
    GlBadge,
    GlButton,
    GlSprintf,
    GlToggle,
  },
  props: {
    incomingEmail: {
      type: String,
      required: true,
    },
    customEmail: {
      type: String,
      required: true,
    },
    smtpAddress: {
      type: String,
      required: true,
    },
    verificationState: {
      type: String,
      required: true,
    },
    verificationError: {
      type: String,
      required: false,
      default: '',
    },
    isEnabled: {
      type: Boolean,
      required: false,
      default: false,
    },
    isSubmitting: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['reset', 'toggle'],
  computed: {
    isVerificationFailed() {
      return this.verificationState === 'failed';
    },
    isVerificationFinished() {
      return this.verificationState === 'finished';
    },
    containerClass() {
      return this.isVerificationFinished ? '' : 'gl-text-center';
    },
    introNote() {
      return this.isVerificationFinished
        ? s__(
            'ServiceDesk|%{customEmail} with SMTP host %{smtpAddress} is %{badgeStart}verified%{badgeEnd}',
          )
        : s__('ServiceDesk|Verify %{customEmail} with SMTP host %{smtpAddress}:');
    },
    badgeVariant() {
      return this.isVerificationFailed ? 'danger' : 'info';
    },
    badgeContent() {
      return this.isVerificationFailed
        ? s__('ServiceDesk|Verification failed')
        : s__('ServiceDesk|Verification started');
    },
    verificationErrorI18nObject() {
      return VERIFICATION_ERRORS[this.verificationError];
    },
    errorLabel() {
      return this.verificationErrorI18nObject?.label;
    },
    errorDescription() {
      return this.verificationErrorI18nObject?.description;
    },
    resetNote() {
      return RESET_PARAGRAPHS[this.verificationState];
    },
  },
};
</script>

<template>
  <div :class="containerClass">
    <p>
      <gl-sprintf :message="introNote">
        <template #customEmail>
          <strong>{{ customEmail }}</strong>
        </template>
        <template #smtpAddress>
          <strong>{{ smtpAddress }}</strong>
        </template>
        <template #badge="{ content }">
          <gl-badge variant="success">{{ content }}</gl-badge>
        </template>
      </gl-sprintf>
    </p>

    <div v-if="!isVerificationFinished" class="gl-mb-5">
      <gl-badge :variant="badgeVariant">{{ badgeContent }}</gl-badge>
    </div>

    <template v-if="isVerificationFinished">
      <gl-toggle
        :value="isEnabled"
        :is-loading="isSubmitting"
        :label="s__('ServiceDesk|Enable custom email address')"
        :help="
          s__(
            'ServiceDesk|When enabled, Service Desk emails will be sent using the provided credentials.',
          )
        "
        label-position="top"
        @change="$emit('toggle', $event)"
      />
      <hr />
    </template>

    <template v-if="verificationError">
      <p class="gl-mb-0">
        <strong>{{ errorLabel }}</strong>
      </p>
      <p>
        <gl-sprintf :message="errorDescription">
          <template #incomingEmail>
            <code>{{ incomingEmail }}</code>
          </template>
        </gl-sprintf>
      </p>
    </template>

    <p>{{ resetNote }}</p>
    <gl-button :loading="isSubmitting" @click="$emit('reset')">
      {{ s__('ServiceDesk|Reset custom email') }}
    </gl-button>
  </div>
</template>
