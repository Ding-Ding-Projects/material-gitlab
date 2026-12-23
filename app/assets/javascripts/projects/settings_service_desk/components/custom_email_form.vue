<script>
import {
  GlButton,
  GlForm,
  GlFormGroup,
  GlFormInputGroup,
  GlFormInput,
  GlLink,
  GlFormSelect,
  GlSprintf,
} from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import {
  isEmptyValue,
  hasMinimumLength,
  isIntegerGreaterThan,
  isServiceDeskSettingEmail,
} from '~/lib/utils/forms';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import { s__ } from '~/locale';

export default {
  name: 'CustomEmailForm',
  customEmailHelpUrl: helpPagePath('user/project/service_desk/configure.html', {
    anchor: 'custom-email-address',
  }),
  components: {
    ClipboardButton,
    GlButton,
    GlForm,
    GlFormGroup,
    GlFormInputGroup,
    GlFormInput,
    GlFormSelect,
    GlLink,
    GlSprintf,
  },
  props: {
    incomingEmail: {
      type: String,
      required: false,
      default: '',
    },
    isSubmitting: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['submit'],
  data() {
    return {
      customEmail: '',
      smtpAddress: '',
      smtpPort: '587',
      smtpUsername: '',
      smtpPassword: '',
      smtpAuthentication: null,
      validationState: {
        customEmail: null,
        smtpAddress: null,
        smtpPort: true,
        smtpUsername: null,
        smtpPassword: null,
      },
    };
  },
  computed: {
    isFormValid() {
      return Object.values(this.validationState).every(Boolean);
    },
  },
  methods: {
    onSubmit() {
      this.triggerVerification();

      if (!this.isFormValid) {
        return;
      }

      this.$emit('submit', this.getRequestFormData());
    },
    getRequestFormData() {
      return {
        custom_email: this.customEmail,
        smtp_address: this.smtpAddress,
        smtp_port: this.smtpPort,
        smtp_username: this.smtpUsername,
        smtp_password: this.smtpPassword,
        smtp_authentication: this.smtpAuthentication,
      };
    },
    onCustomEmailChange() {
      this.validateCustomEmail();

      if (this.validationState.customEmail && isEmptyValue(this.smtpUsername)) {
        this.smtpUsername = this.customEmail;
        this.validateSmtpUsername();
      }
    },
    validateCustomEmail() {
      this.validationState.customEmail = isServiceDeskSettingEmail(this.customEmail);
    },
    validateSmtpAddress() {
      this.validationState.smtpAddress = !isEmptyValue(this.smtpAddress);
    },
    validateSmtpPort() {
      this.validationState.smtpPort = isIntegerGreaterThan(this.smtpPort, 0);
    },
    validateSmtpUsername() {
      this.validationState.smtpUsername = !isEmptyValue(this.smtpUsername);
    },
    validateSmtpPassword() {
      this.validationState.smtpPassword = hasMinimumLength(this.smtpPassword, 8);
    },
    triggerVerification() {
      this.validateCustomEmail();
      this.validateSmtpAddress();
      this.validateSmtpPort();
      this.validateSmtpUsername();
      this.validateSmtpPassword();
    },
    getSmtpAuthenticationOptions() {
      return [
        {
          text: s__('ServiceDesk|Let GitLab select a server-supported method (recommended)'),
          value: null,
        },
        {
          text: s__('ServiceDesk|Plain'),
          value: 'plain',
        },
        {
          text: s__('ServiceDesk|Login'),
          value: 'login',
        },
        {
          text: s__('ServiceDesk|CRAM-MD5'),
          value: 'cram_md5',
        },
      ];
    },
  },
};
</script>

<template>
  <div>
    <p>
      <gl-sprintf
        :message="
          s__(
            'ServiceDesk|Connect a custom email address your customers can use to create Service Desk issues. Forward all emails from your custom email address to the Service Desk email address of this project. GitLab will send Service Desk emails from the custom address on your behalf using your SMTP credentials. %{linkStart}Learn more about prerequisites and the verification process%{linkEnd}.',
          )
        "
      >
        <template #link="{ content }">
          <gl-link :href="$options.customEmailHelpUrl" class="gl-inline-block" target="_blank">
            {{ content }}
          </gl-link>
        </template>
      </gl-sprintf>
    </p>
    <gl-form class="js-quick-submit" @submit.prevent="onSubmit">
      <gl-form-group
        :label="s__('ServiceDesk|Service Desk email address to forward emails to')"
        label-for="custom-email-form-forwarding"
        class="gl-mt-3"
      >
        <gl-form-input-group>
          <gl-form-input
            id="custom-email-form-forwarding"
            ref="service-desk-incoming-email"
            type="text"
            :aria-label="s__('ServiceDesk|Service Desk email address to forward emails to')"
            :value="incomingEmail"
            :disabled="true"
          />
          <template #append>
            <clipboard-button
              :title="s__('ServiceDesk|Copy Service Desk email address')"
              :text="incomingEmail"
              css-class="input-group-text"
            />
          </template>
        </gl-form-input-group>
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|Custom email address')"
        label-for="custom-email-form-custom-email"
        :invalid-feedback="
          s__('ServiceDesk|Custom email is required and must be a valid email address.')
        "
        class="gl-mt-3"
        :description="
          s__(
            'ServiceDesk|Email address your customers can use to send support requests. It must support sub-addressing.',
          )
        "
      >
        <!-- eslint-disable @gitlab/vue-require-i18n-attribute-strings -->
        <gl-form-input
          id="custom-email-form-custom-email"
          v-model.trim="customEmail"
          data-testid="form-custom-email"
          :aria-label="s__('ServiceDesk|Custom email address')"
          placeholder="contact@example.com"
          type="email"
          :state="validationState.customEmail"
          :required="true"
          :disabled="isSubmitting"
          @change="onCustomEmailChange"
        />
        <!-- eslint-enable @gitlab/vue-require-i18n-attribute-strings -->
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|SMTP host')"
        label-for="custom-email-form-smtp-address"
        :invalid-feedback="s__('ServiceDesk|SMTP address is required and must be resolvable.')"
        class="gl-mt-3"
      >
        <!-- eslint-disable @gitlab/vue-require-i18n-attribute-strings -->
        <gl-form-input
          id="custom-email-form-smtp-address"
          v-model.trim="smtpAddress"
          data-testid="form-smtp-address"
          :aria-label="s__('ServiceDesk|SMTP host')"
          placeholder="smtp.example.com"
          type="email"
          :state="validationState.smtpAddress"
          :required="true"
          :disabled="isSubmitting"
          @change="validateSmtpAddress"
        />
        <!-- eslint-enable @gitlab/vue-require-i18n-attribute-strings -->
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|SMTP port')"
        label-for="custom-email-form-smtp-port"
        :invalid-feedback="
          s__('ServiceDesk|SMTP port is required and must be a port number larger than 0.')
        "
        class="gl-mt-3"
        :description="s__('ServiceDesk|Common ports are 587 when using TLS, and 25 when not.')"
      >
        <!-- eslint-disable @gitlab/vue-require-i18n-attribute-strings -->
        <gl-form-input
          id="custom-email-form-smtp-port"
          v-model.trim="smtpPort"
          data-testid="form-smtp-port"
          :aria-label="s__('ServiceDesk|SMTP port')"
          placeholder="587"
          type="number"
          :state="validationState.smtpPort"
          :required="true"
          :disabled="isSubmitting"
          @change="validateSmtpPort"
        />
        <!-- eslint-enable @gitlab/vue-require-i18n-attribute-strings -->
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|SMTP username')"
        label-for="custom-email-form-smtp-username"
        :invalid-feedback="s__('ServiceDesk|SMTP username is required.')"
        class="gl-mt-3"
      >
        <!-- eslint-disable @gitlab/vue-require-i18n-attribute-strings -->
        <gl-form-input
          id="custom-email-form-smtp-username"
          v-model.trim="smtpUsername"
          data-testid="form-smtp-username"
          :aria-label="s__('ServiceDesk|SMTP username')"
          placeholder="contact@example.com"
          :state="validationState.smtpUsername"
          :required="true"
          :disabled="isSubmitting"
          @change="validateSmtpUsername"
        />
        <!-- eslint-enable @gitlab/vue-require-i18n-attribute-strings -->
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|SMTP password')"
        label-for="custom-email-form-smtp-password"
        :invalid-feedback="
          s__('ServiceDesk|SMTP password is required and must be at least 8 characters long.')
        "
        class="gl-mt-3"
        :description="s__('ServiceDesk|Minimum 8 characters long.')"
      >
        <gl-form-input
          id="custom-email-form-smtp-password"
          v-model.trim="smtpPassword"
          data-testid="form-smtp-password"
          :aria-label="s__('ServiceDesk|SMTP password')"
          type="password"
          :state="validationState.smtpPassword"
          :required="true"
          :disabled="isSubmitting"
          @change="validateSmtpPassword"
        />
      </gl-form-group>

      <gl-form-group
        :label="s__('ServiceDesk|SMTP authentication method')"
        label-for="custom-email-form-smtp-password"
        class="gl-mt-3"
      >
        <gl-form-select
          id="custom-email-form-smtp-authentication"
          v-model.trim="smtpAuthentication"
          :options="getSmtpAuthenticationOptions()"
          :aria-label="s__('ServiceDesk|SMTP authentication method')"
          :disabled="isSubmitting"
        />
      </gl-form-group>

      <gl-button
        type="submit"
        variant="confirm"
        class="gl-mt-5"
        data-testid="form-submit"
        :disabled="!isFormValid"
        :loading="isSubmitting"
        @click="onSubmit"
      >
        {{ s__('ServiceDesk|Save and test connection') }}
      </gl-button>
    </gl-form>
  </div>
</template>
