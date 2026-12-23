<script>
import {
  GlFormGroup,
  GlFormInput,
  GlFormInputGroup,
  GlModal,
  GlLoadingIcon,
  GlSprintf,
  GlLink,
  GlIcon,
  GlAlert,
} from '@gitlab/ui';
import { __ } from '~/locale';
import SimpleCopyButton from '~/vue_shared/components/simple_copy_button.vue';

export default {
  name: 'ConfigureFeatureFlagsModal',
  components: {
    GlFormGroup,
    GlFormInput,
    GlFormInputGroup,
    GlModal,
    SimpleCopyButton,
    GlIcon,
    GlLoadingIcon,
    GlSprintf,
    GlLink,
    GlAlert,
  },

  inject: [
    'projectName',
    'featureFlagsHelpPagePath',
    'unleashApiUrl',
    'featureFlagsClientExampleHelpPagePath',
    'featureFlagsClientLibrariesHelpPagePath',
  ],

  props: {
    instanceId: {
      type: String,
      required: true,
    },
    modalId: {
      type: String,
      required: false,
      default: 'configure-feature-flags',
    },
    isRotating: {
      type: Boolean,
      required: true,
    },
    hasRotateError: {
      type: Boolean,
      required: true,
    },
    canUserRotateToken: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['token'],
  data() {
    return {
      enteredProjectName: '',
    };
  },
  computed: {
    cancelActionProps() {
      return {
        text: __('Close'),
        attributes: {
          category: 'secondary',
        },
      };
    },
    canRegenerateInstanceId() {
      return this.canUserRotateToken && this.enteredProjectName === this.projectName;
    },
    regenerateInstanceIdActionProps() {
      return this.canUserRotateToken
        ? {
            text: __('Regenerate instance ID'),
            attributes: {
              category: 'secondary',
              disabled: !this.canRegenerateInstanceId,
              loading: this.isRotating,
              variant: 'danger',
            },
          }
        : null;
    },
  },

  methods: {
    clearState() {
      this.enteredProjectName = '';
    },
    rotateToken() {
      this.$emit('token');
      this.clearState();
    },
  },
};
</script>
<template>
  <gl-modal
    :modal-id="modalId"
    :action-primary="cancelActionProps"
    :action-secondary="regenerateInstanceIdActionProps"
    @secondary.prevent="rotateToken"
    @hide="clearState"
    @primary="clearState"
  >
    <template #modal-title>
      {{ s__('FeatureFlags|Configure feature flags') }}
    </template>
    <p>
      <gl-sprintf
        :message="
          s__(
            'FeatureFlags|Install a %{docsLinkAnchoredStart}compatible client library%{docsLinkAnchoredEnd} and specify the API URL, application name, and instance ID during the configuration setup. %{docsLinkStart}More Information%{docsLinkEnd}',
          )
        "
      >
        <template #docsLinkAnchored="{ content }">
          <gl-link
            :href="featureFlagsClientLibrariesHelpPagePath"
            target="_blank"
            data-testid="help-client-link"
          >
            {{ content }}
          </gl-link>
        </template>
        <template #docsLink="{ content }">
          <gl-link :href="featureFlagsHelpPagePath" target="_blank" data-testid="help-link">{{
            content
          }}</gl-link>
        </template>
      </gl-sprintf>
    </p>
    <gl-alert variant="warning" class="gl-mb-5" :dismissible="false">
      <gl-sprintf
        :message="
          s__(
            'FeatureFlags|Set the Unleash client application name to the name of the environment your application runs in. This value is used to match environment scopes. See the %{linkStart}example client configuration%{linkEnd}.',
          )
        "
      >
        <template #link="{ content }">
          <gl-link :href="featureFlagsClientExampleHelpPagePath" target="_blank">{{
            content
          }}</gl-link>
        </template>
      </gl-sprintf>
    </gl-alert>
    <gl-form-group :label="s__('FeatureFlags|API URL')" label-for="api-url">
      <gl-form-input-group id="api-url" :value="unleashApiUrl" readonly type="text" name="api-url">
        <template #append>
          <simple-copy-button :text="unleashApiUrl" :title="__('Copy URL')" />
        </template>
      </gl-form-input-group>
    </gl-form-group>
    <gl-form-group :label="s__('FeatureFlags|Instance ID')" label-for="instance_id">
      <gl-form-input-group>
        <gl-form-input
          id="instance_id"
          :value="instanceId"
          type="text"
          name="instance_id"
          readonly
          :disabled="isRotating"
        />
        <gl-loading-icon
          v-if="isRotating"
          size="sm"
          class="gl-absolute gl-right-5 gl-mr-7 gl-self-center"
        />

        <template #append>
          <simple-copy-button :text="instanceId" :title="__('Copy ID')" :disabled="isRotating" />
        </template>
      </gl-form-input-group>
    </gl-form-group>
    <div
      v-if="hasRotateError"
      class="gl-mb-3 gl-flex gl-items-center gl-font-normal gl-text-danger"
      data-testid="rotate-error"
    >
      <gl-icon name="warning" class="gl-mr-2" />
      <span>{{ __('Unable to generate new instance ID') }}</span>
    </div>
    <gl-alert v-if="canUserRotateToken" variant="danger" class="gl-mb-5" :dismissible="false">
      {{
        __(
          'Regenerating the instance ID can break integration depending on the client you are using.',
        )
      }}
    </gl-alert>
    <p v-if="canUserRotateToken" data-testid="prevent-accident-text">
      <gl-sprintf
        :message="
          s__(
            'FeatureFlags|To prevent accidental actions we ask you to confirm your intention. Please type %{projectName} to proceed or close this dialog to cancel.',
          )
        "
      >
        <template #projectName>
          <span class="gl-font-bold gl-text-danger">{{ projectName }}</span>
        </template>
      </gl-sprintf>
    </p>
    <gl-form-group :label="__('Confirm project name')" label-for="project_name_verification">
      <gl-form-input
        v-if="canUserRotateToken"
        id="project_name_verification"
        v-model="enteredProjectName"
        name="project_name"
        type="text"
        :disabled="isRotating"
      />
    </gl-form-group>
  </gl-modal>
</template>
