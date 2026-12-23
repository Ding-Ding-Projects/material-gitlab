<script>
import {
  GlAlert,
  GlButton,
  GlEmptyState,
  GlLoadingIcon,
  GlModalDirective as GlModal,
} from '@gitlab/ui';
import { mapActions, mapState } from 'pinia';
import { useUserListShow } from '~/user_lists/store/show';
import { states, ADD_USER_MODAL_ID } from '../constants/show';
import AddUserModal from './add_user_modal.vue';

const commonTableClasses = ['gl-py-5', 'gl-border-b-1', 'gl-border-b-solid', 'gl-border-default'];

export default {
  name: 'UserList',
  components: {
    GlAlert,
    GlButton,
    GlEmptyState,
    GlLoadingIcon,
    AddUserModal,
  },
  directives: {
    GlModal,
  },
  props: {
    emptyStatePath: {
      required: true,
      type: String,
    },
  },
  classes: {
    headerClasses: [
      'gl-flex',
      'gl-justify-between',
      'gl-pb-5',
      'gl-border-b-1',
      'gl-border-b-solid',
      'gl-border-default',
    ].join(' '),
    tableHeaderClasses: commonTableClasses.join(' '),
    tableRowClasses: [
      ...commonTableClasses,
      'gl-flex',
      'gl-justify-between',
      'gl-items-center',
    ].join(' '),
  },
  ADD_USER_MODAL_ID,
  computed: {
    ...mapState(useUserListShow, ['userList', 'userIds', 'state', 'errorMessage']),
    name() {
      return this.userList?.name ?? '';
    },
    hasUserIds() {
      return this.userIds.length > 0;
    },
    isLoading() {
      return this.state === states.LOADING;
    },
    hasError() {
      return this.state === states.ERROR;
    },
    editPath() {
      return this.userList?.edit_path;
    },
  },
  mounted() {
    this.fetchUserList();
  },
  methods: {
    ...mapActions(useUserListShow, [
      'fetchUserList',
      'dismissErrorAlert',
      'removeUserId',
      'addUserIds',
    ]),
  },
};
</script>
<template>
  <div>
    <gl-alert v-if="hasError" variant="danger" @dismiss="dismissErrorAlert">
      {{ errorMessage || __('Unable to load user list. Reload the page and try again.') }}
    </gl-alert>
    <gl-loading-icon v-if="isLoading" size="xl" class="gl-mt-6" />
    <div v-else>
      <add-user-modal @add-users="addUserIds" />
      <div :class="$options.classes.headerClasses">
        <div>
          <h3>{{ name }}</h3>
          <h4 class="gl-text-subtle">{{ s__('UserLists|User IDs') }}</h4>
        </div>
        <div class="gl-mt-6">
          <gl-button v-if="editPath" :href="editPath" data-testid="edit-user-list" class="gl-mr-3">
            {{ s__('UserLists|Edit') }}
          </gl-button>
          <gl-button
            v-gl-modal="$options.ADD_USER_MODAL_ID"
            data-testid="add-users"
            variant="confirm"
          >
            {{ s__('UserLists|Add Users') }}
          </gl-button>
        </div>
      </div>
      <div v-if="hasUserIds">
        <div :class="$options.classes.tableHeaderClasses">
          {{ s__('UserLists|User ID') }}
        </div>
        <div
          v-for="id in userIds"
          :key="id"
          data-testid="user-id-row"
          :class="$options.classes.tableRowClasses"
        >
          <span data-testid="user-id">{{ id }}</span>
          <gl-button
            category="secondary"
            variant="danger"
            icon="remove"
            :aria-label="__('Remove user')"
            data-testid="delete-user-id"
            @click="removeUserId(id)"
          />
        </div>
      </div>
      <gl-empty-state
        v-else
        :title="s__('UserLists|There are no users')"
        :description="
          s__('UserLists|Define a set of users to be used within feature flag strategies')
        "
        :svg-path="emptyStatePath"
        :svg-height="150"
      />
    </div>
  </div>
</template>
