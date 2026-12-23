<script>
import { GlAlert, GlCard, GlEmptyState } from '@gitlab/ui';
import emptyCloudSvg from '@gitlab/svgs/dist/illustrations/empty-state/empty-cloud-md.svg?url';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import showGlobalToast from '~/vue_shared/plugins/global_toast';
import getClaudeMembersQuery from '../../graphql/member_access/claude_members.query.graphql';
import enableClaudeMembersMutation from '../../graphql/member_access/enable_claude_members.mutation.graphql';
import ClaudeMemberDisableModal from './claude_member_disable_modal.vue';
import ClaudeMembersList from './claude_members_list.vue';

export default {
  name: 'ClaudeMemberAccess',
  components: {
    ClaudeMemberDisableModal,
    ClaudeMembersList,
    GlAlert,
    GlCard,
    GlEmptyState,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    enabled: {
      type: Boolean,
      required: true,
    },
    canManage: {
      type: Boolean,
      required: false,
      default: false,
    },
    setupPath: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      selected: [],
      modalMembers: [],
      isModalVisible: false,
      isEnabling: false,
      hasEnableError: false,
      focusAfterModal: null,
      focusOrigin: null,
    };
  },
  computed: {
    // The description asks the reader to enable the integration, so it goes with the button.
    emptyStateDescription() {
      return this.canManage
        ? s__(
            'AiGovernance|Enable the integration to let your team use Claude with your GitLab projects, with access and tool permissions you control.',
          )
        : null;
    },
    emptyStateButtonText() {
      return this.canManage ? s__('AiGovernance|Enable integration') : null;
    },
  },
  methods: {
    onSelect(members) {
      this.selected = members;
    },
    askToDisable(members) {
      if (this.isEnabling) return;

      this.hasEnableError = false;
      this.focusOrigin = document.activeElement;
      this.modalMembers = members;
      this.isModalVisible = true;
    },
    async onDisabled(users) {
      const members = this.modalMembers;

      await this.refreshList();
      this.dropFromSelection(members);
      // The button that opened the modal may be gone, so the modal cannot put the focus back itself.
      this.focusAfterModal = members;
      this.isModalVisible = false;
      showGlobalToast(this.disabledText(members, users));
    },
    async onModalHidden() {
      this.modalMembers = [];
      if (!this.focusAfterModal) return;

      const members = this.focusAfterModal;
      this.focusAfterModal = null;
      // The modal returns the focus to its opener a tick later, and that button may now belong to another row.
      await this.$nextTick();
      this.focusAfter(members);
    },
    async enable(members) {
      if (this.isEnabling) return;

      this.isEnabling = true;
      this.hasEnableError = false;
      this.focusOrigin = document.activeElement;

      let users;
      try {
        const { data } = await this.$apollo.mutate({
          mutation: enableClaudeMembersMutation,
          variables: {
            groupPath: this.groupFullPath,
            userIds: members.map(({ user }) => user.id),
          },
        });
        const payload = data?.claudeMembersEnable;

        users = payload?.errors?.length ? null : payload?.users;
      } catch (error) {
        Sentry.captureException(error);
      }

      if (!users) {
        this.isEnabling = false;
        this.hasEnableError = true;
        // The message is above the list, out of view from a row further down.
        await this.$nextTick();
        if (!this.hasFocusMovedOn()) this.$refs.enableError?.focus();
        return;
      }

      await this.refreshList();
      this.dropFromSelection(members);
      // Stays busy until the new rows are on the page, so a second click cannot act on an old row.
      this.isEnabling = false;
      showGlobalToast(this.enabledText(members, users));
      await this.$nextTick();
      this.focusAfter(members);
    },
    dismissEnableError() {
      this.hasEnableError = false;
      // The focus was moved into the message, which is now gone.
      this.$refs.list?.focusRows();
    },
    async refreshList() {
      // Nothing to refresh once the tab was left: the list reads the members again when it is opened.
      if (!this.$refs.list) return;

      try {
        await this.$apollo.getClient().refetchQueries({ include: [getClaudeMembersQuery] });
      } catch {
        // The list reports its own load error.
      }
      await this.$nextTick();
    },
    // Members another Owner changed first are in the wanted state too, so every member sent leaves.
    dropFromSelection(members) {
      const ids = members.map(({ user }) => user.id);

      this.selected = this.selected.filter(({ user }) => !ids.includes(user.id));
    },
    focusAfter(members) {
      const { list } = this.$refs;
      if (!list || this.hasFocusMovedOn()) return;

      if (members.length !== 1 || !list.focusMemberAction(members[0].user.id)) {
        list.focusRows();
      }
    },
    // Someone who went elsewhere while the request ran, to tick another member for one, keeps the focus there.
    hasFocusMovedOn() {
      const { activeElement } = document;

      return activeElement !== document.body && activeElement !== this.focusOrigin;
    },
    disabledText(members, users) {
      if (!users.length) return s__('AiGovernance|Access was already disabled.');
      if (members.length === 1) {
        return sprintf(
          s__('AiGovernance|Claude access disabled for %{name}'),
          { name: members[0].user.name },
          false,
        );
      }

      return sprintf(
        n__(
          'AiGovernance|Claude access disabled for %{count} member',
          'AiGovernance|Claude access disabled for %{count} members',
          users.length,
        ),
        { count: formatNumber(users.length) },
      );
    },
    enabledText(members, users) {
      if (!users.length) return s__('AiGovernance|Access was already enabled.');
      if (members.length === 1) {
        return sprintf(
          s__('AiGovernance|Claude access enabled for %{name}'),
          { name: members[0].user.name },
          false,
        );
      }

      return sprintf(
        n__(
          'AiGovernance|Claude access enabled for %{count} member',
          'AiGovernance|Claude access enabled for %{count} members',
          users.length,
        ),
        { count: formatNumber(users.length) },
      );
    },
  },
  emptyCloudSvg,
};
</script>

<template>
  <div>
    <gl-card v-if="!enabled" data-testid="claude-member-access-off">
      <gl-empty-state
        :title="s__('AiGovernance|Integration is disabled')"
        :description="emptyStateDescription"
        :svg-path="$options.emptyCloudSvg"
        :svg-height="100"
        :primary-button-text="emptyStateButtonText"
        :primary-button-link="setupPath"
      />
    </gl-card>

    <template v-else>
      <gl-alert
        v-if="hasEnableError"
        ref="enableError"
        variant="danger"
        class="gl-mb-5"
        data-testid="claude-member-access-enable-error"
        @dismiss="dismissEnableError"
      >
        {{ s__('AiGovernance|Could not enable access. Try again.') }}
      </gl-alert>

      <claude-members-list
        ref="list"
        :group-full-path="groupFullPath"
        :selected="selected"
        :busy="isEnabling"
        :can-manage="canManage"
        @select="onSelect"
        @disable="askToDisable"
        @enable="enable"
      />

      <claude-member-disable-modal
        v-if="canManage"
        :group-full-path="groupFullPath"
        :members="modalMembers"
        :visible="isModalVisible"
        @change="isModalVisible = $event"
        @disabled="onDisabled"
        @hidden="onModalHidden"
      />
    </template>
  </div>
</template>
