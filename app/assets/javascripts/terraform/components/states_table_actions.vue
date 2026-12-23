<script>
import {
  GlDisclosureDropdown,
  GlDisclosureDropdownItem,
  GlFormGroup,
  GlFormInput,
  GlModal,
  GlModalDirective,
  GlSprintf,
  GlToastMixin,
} from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import getStatesQuery from '../graphql/queries/get_states.query.graphql';
import addDataToState from '../graphql/mutations/add_data_to_state.mutation.graphql';
import deletePermanentlyState from '../graphql/mutations/delete_permanently_state.mutation.graphql';
import lockState from '../graphql/mutations/lock_state.mutation.graphql';
import removeState from '../graphql/mutations/remove_state.mutation.graphql';
import restoreState from '../graphql/mutations/restore_state.mutation.graphql';
import unlockState from '../graphql/mutations/unlock_state.mutation.graphql';
import InitCommandModal from './init_command_modal.vue';

export default {
  name: 'StatesTableActions',
  components: {
    GlDisclosureDropdown,
    GlDisclosureDropdownItem,
    GlFormGroup,
    GlFormInput,
    GlModal,
    GlSprintf,
    InitCommandModal,
  },
  directives: {
    GlModalDirective,
  },
  mixins: [GlToastMixin, glFeatureFlagsMixin()],
  inject: {
    canLockTerraformState: { default: false },
    canUnlockTerraformState: { default: false },
    canDeleteTerraformState: { default: false },
    canRestoreTerraformState: { default: false },
  },
  props: {
    state: {
      required: true,
      type: Object,
    },
  },
  data() {
    return {
      showRemoveModal: false,
      removeConfirmText: '',
      showCommandModal: false,
    };
  },
  restoreItem: { text: s__('Terraform|Restore') },
  deletePermanentlyItem: { text: s__('Terraform|Delete permanently'), variant: 'danger' },
  copyInitCommandItem: { text: s__('Terraform|Copy Terraform init command') },
  unlockItem: { text: s__('Terraform|Unlock') },
  lockItem: { text: s__('Terraform|Lock') },
  removeItem: { text: s__('Terraform|Remove'), variant: 'danger' },
  computed: {
    cancelModalProps() {
      return {
        text: s__('Terraform|Cancel'),
        attributes: {},
      };
    },
    disableModalSubmit() {
      return this.removeConfirmText !== this.state.name;
    },
    delayedDeletionEnabled() {
      return Boolean(this.glFeatures.terraformStateDelayedDeletion);
    },
    loading() {
      return this.state.loadingLock || this.state.loadingRemove || this.state.loadingRestore;
    },
    modalHeader() {
      return this.isPendingDeletion()
        ? s__('Terraform|Are you sure you want to remove the Terraform State %{name} permanently?')
        : s__('Terraform|Are you sure you want to remove the Terraform State %{name}?');
    },
    modalBody() {
      if (this.isPendingDeletion()) {
        return s__(
          'Terraform|This will permanently delete the state file %{name} and all its versions. This action cannot be undone.',
        );
      }

      return this.delayedDeletionEnabled && this.state.latestVersion
        ? s__(
            'Terraform|You are about to remove the state file %{name}. The state will be scheduled for deletion. You can restore it from the state list within 7 days.',
          )
        : s__(
            'Terraform|You are about to remove the state file %{name}. This will permanently delete all the State versions and history. The infrastructure provisioned previously will remain intact, and only the state file with all its versions will be removed. This action cannot be undone.',
          );
    },
    isDeletionInProgress() {
      // The grace period has ended, so the backend rejects a restore.
      return (
        this.delayedDeletionEnabled && Boolean(this.state.deletedAt) && !this.isPendingDeletion()
      );
    },
    showActionsMenu() {
      if (this.isDeletionInProgress) return false;

      return this.isPendingDeletion()
        ? this.canRestoreTerraformState || this.canDeleteTerraformState
        : true;
    },
    primaryModalProps() {
      return {
        text: this.isPendingDeletion()
          ? s__('Terraform|Delete permanently')
          : s__('Terraform|Remove'),
        attributes: {
          disabled: this.disableModalSubmit,
          variant: 'danger',
          type: 'submit',
          form: this.$options.removeFormId,
        },
      };
    },
    downloadItem() {
      return {
        text: s__('Terraform|Download JSON'),
        href: this.state.latestVersion?.downloadPath,
        extraAttrs: { download: `${this.state.name}.json` },
      };
    },
    commandModalId() {
      return `init-command-modal-${this.state.name}`;
    },
    modalInputId() {
      return `terraform-state-remove-input-${this.state.name}`;
    },
  },
  methods: {
    isPendingDeletion() {
      return (
        this.delayedDeletionEnabled &&
        Boolean(this.state.permanentDeletionAt) &&
        new Date(this.state.permanentDeletionAt).getTime() > Date.now()
      );
    },
    hideModal() {
      this.showRemoveModal = false;
      this.removeConfirmText = '';
    },
    lock() {
      this.updateStateCache({
        _showDetails: false,
        errorMessages: [],
        loadingLock: true,
        loadingRemove: false,
      });

      this.stateActionMutation(lockState);
    },
    unlock() {
      this.updateStateCache({
        _showDetails: false,
        errorMessages: [],
        loadingLock: true,
        loadingRemove: false,
      });

      this.stateActionMutation(unlockState);
    },
    updateStateCache(newData) {
      this.$apollo.mutate({
        mutation: addDataToState,
        variables: {
          terraformState: {
            ...this.state,
            ...newData,
          },
        },
      });
    },
    remove() {
      if (!this.disableModalSubmit) {
        this.hideModal();

        this.updateStateCache({
          _showDetails: false,
          errorMessages: [],
          loadingLock: false,
          loadingRemove: true,
        });

        if (this.isPendingDeletion()) {
          // The backend deletes asynchronously, so a refetch can still return this state.
          // Drop it from the cached list instead.
          this.stateActionMutation(
            deletePermanentlyState,
            sprintf(s__('Terraform|%{name} permanently deleted'), { name: this.state.name }),
            { update: this.removeStateFromCache },
          );
        } else {
          this.stateActionMutation(
            removeState,
            sprintf(s__('Terraform|%{name} successfully removed'), { name: this.state.name }),
          );
        }
      }
    },
    restore() {
      this.updateStateCache({
        _showDetails: false,
        errorMessages: [],
        loadingLock: false,
        loadingRemove: false,
        loadingRestore: true,
      });

      this.stateActionMutation(
        restoreState,
        sprintf(s__('Terraform|%{name} successfully restored'), { name: this.state.name }),
      );
    },
    removeStateFromCache(cache, { data }) {
      if (data?.terraformStateDeletePermanently?.errors?.length) return;

      const projectRefs = [];
      cache.modify({
        fields: {
          project: (projectRef) => {
            projectRefs.push(projectRef);
            return projectRef;
          },
        },
      });

      projectRefs.forEach((projectRef) => {
        cache.modify({
          id: cache.identify(projectRef),
          fields: {
            terraformStates: (connection, { readField }) => {
              const nodes = connection.nodes.filter(
                (node) => readField('id', node) !== this.state.id,
              );

              if (nodes.length === connection.nodes.length) return connection;

              return { ...connection, count: connection.count - 1, nodes };
            },
          },
        });
      });
    },
    stateActionMutation(
      mutation,
      successMessage = null,
      mutationOptions = { refetchQueries: [getStatesQuery], awaitRefetchQueries: true },
    ) {
      let errorMessages = [];

      this.$apollo
        .mutate({
          mutation,
          variables: {
            stateID: this.state.id,
          },
          notifyOnNetworkStatusChange: true,
          ...mutationOptions,
        })
        .then(({ data }) => {
          errorMessages =
            data?.terraformStateDelete?.errors ||
            data?.terraformStateLock?.errors ||
            data?.terraformStateUnlock?.errors ||
            data?.terraformStateRestore?.errors ||
            data?.terraformStateDeletePermanently?.errors ||
            [];

          if (errorMessages.length === 0 && successMessage) {
            this.$toast.show(successMessage);
          }
        })
        .catch(() => {
          errorMessages = [s__('Terraform|An error occurred while changing the state file')];
        })
        .finally(() => {
          this.updateStateCache({
            _showDetails: Boolean(errorMessages.length),
            errorMessages,
            loadingLock: false,
            loadingRemove: false,
            loadingRestore: false,
          });
        });
    },
    copyInitCommand() {
      this.showCommandModal = true;
    },
  },
  removeFormId: 'remove-state-form',
};
</script>

<template>
  <div>
    <gl-disclosure-dropdown
      v-if="showActionsMenu"
      icon="ellipsis_v"
      no-caret
      category="tertiary"
      placement="bottom-end"
      text-sr-only
      :toggle-text="s__('Terraform|Actions')"
      :data-testid="`terraform-state-actions-${state.name}`"
      :disabled="loading"
    >
      <template v-if="isPendingDeletion()">
        <gl-disclosure-dropdown-item
          v-if="canRestoreTerraformState"
          data-testid="terraform-state-restore"
          :item="$options.restoreItem"
          @action="restore"
        />

        <gl-disclosure-dropdown-item
          v-if="canDeleteTerraformState"
          data-testid="terraform-state-delete-permanently"
          :item="$options.deletePermanentlyItem"
          @action="showRemoveModal = true"
        />
      </template>

      <template v-else>
        <gl-disclosure-dropdown-item
          v-gl-modal-directive="commandModalId"
          data-testid="terraform-state-copy-init-command"
          :item="$options.copyInitCommandItem"
          @action="copyInitCommand"
        />

        <gl-disclosure-dropdown-item
          v-if="state.latestVersion"
          data-testid="terraform-state-download"
          :item="downloadItem"
        />

        <gl-disclosure-dropdown-item
          v-if="state.lockedAt && canUnlockTerraformState"
          data-testid="terraform-state-unlock"
          :item="$options.unlockItem"
          @action="unlock"
        />

        <gl-disclosure-dropdown-item
          v-if="!state.lockedAt && canLockTerraformState"
          data-testid="terraform-state-lock"
          :item="$options.lockItem"
          @action="lock"
        />

        <gl-disclosure-dropdown-item
          v-if="canDeleteTerraformState"
          data-testid="terraform-state-remove"
          :item="$options.removeItem"
          @action="showRemoveModal = true"
        />
      </template>
    </gl-disclosure-dropdown>

    <gl-modal
      :modal-id="`terraform-state-actions-remove-modal-${state.name}`"
      :visible="showRemoveModal"
      :action-primary="primaryModalProps"
      :action-cancel="cancelModalProps"
      @ok="remove"
      @cancel="hideModal"
      @close="hideModal"
      @hide="hideModal"
    >
      <template #modal-title>
        <gl-sprintf :message="modalHeader">
          <template #name>
            <span>{{ state.name }}</span>
          </template>
        </gl-sprintf>
      </template>

      <form :id="$options.removeFormId" @submit.prevent="remove">
        <p>
          <gl-sprintf :message="modalBody">
            <template #name>
              <code>{{ state.name }}</code>
            </template>
          </gl-sprintf>
        </p>

        <gl-form-group :label-for="modalInputId">
          <template #label>
            <gl-sprintf
              :message="
                s__('Terraform|To remove the State file and its versions, type %{name} to confirm:')
              "
            >
              <template #name>
                <code>{{ state.name }}</code>
              </template>
            </gl-sprintf>
          </template>
          <gl-form-input :id="modalInputId" ref="input" v-model="removeConfirmText" type="text" />
        </gl-form-group>
      </form>
    </gl-modal>

    <init-command-modal
      v-if="showCommandModal"
      :modal-id="commandModalId"
      :state-name="state.name"
    />
  </div>
</template>
