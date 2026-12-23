<script>
import { GlButton, GlPopover, GlTooltipDirective } from '@gitlab/ui';
import EMPTY_SECURE_SVG_URL from '@gitlab/svgs/dist/illustrations/empty-state/empty-secure-md.svg?url';
import { createAlert } from '~/alert';
import { visitUrl } from '~/lib/utils/url_utility';
import { s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import { groupSettingsSecurePath } from 'ee/lib/utils/path_helpers/group';
import enableMutation from '../graphql/mutations/dependency_firewall_enable.mutation.graphql';
import entryQuery from '../graphql/queries/dependency_firewall_entry.query.graphql';
import CommonQuestions from './common_questions.vue';
import EnableWithCreditsModal from './enable_with_credits_modal.vue';

export default {
  name: 'DependencyFirewallEntryApp',
  components: { GlButton, GlPopover, DetailLayout, CommonQuestions, EnableWithCreditsModal },
  directives: { GlTooltip: GlTooltipDirective },
  props: {
    fullPath: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      canEnable: false,
      isModalVisible: false,
      isEnabling: false,
      alert: null,
    };
  },
  apollo: {
    canEnable: {
      query: entryQuery,
      variables() {
        return { fullPath: this.fullPath };
      },
      update(data) {
        return Boolean(data.group?.userPermissions?.enableDependencyFirewall);
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  methods: {
    async enable() {
      this.alert?.dismiss();
      this.isModalVisible = false;
      this.isEnabling = true;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: enableMutation,
          variables: { groupPath: this.fullPath },
        });
        const [error] = data.dependencyFirewallEnable.errors;
        if (error) throw new Error(error);

        visitUrl(groupSettingsSecurePath(this.fullPath));
      } catch (error) {
        this.isEnabling = false;
        this.alert = createAlert({
          message: s__(
            'DependencyFirewall|An error occurred while enabling the dependency firewall.',
          ),
          captureError: true,
          error,
        });
      }
    },
  },
  EMPTY_SECURE_SVG_URL,
  i18n: {
    enablingTitle: s__('DependencyFirewall|Enabling dependency firewall'),
    enablingBody: s__(
      'DependencyFirewall|Do not close this page until the dependency firewall is finished setting up.',
    ),
  },
};
</script>

<template>
  <detail-layout :heading="s__('DependencyFirewall|Dependency firewall')">
    <section
      class="gl-border gl-flex gl-flex-wrap gl-items-start gl-justify-center gl-gap-x-12 gl-gap-y-7 gl-rounded-lg gl-border-default gl-px-8 gl-py-11"
    >
      <div class="gl-flex gl-max-w-75 gl-grow gl-basis-48 gl-flex-col gl-items-start gl-gap-7">
        <img
          :src="$options.EMPTY_SECURE_SVG_URL"
          :alt="''"
          width="60"
          height="60"
          data-testid="entry-offer-illustration"
        />
        <div class="gl-flex gl-flex-col gl-gap-4">
          <h2 class="gl-heading-1 !gl-m-0">
            {{ s__('DependencyFirewall|Keep risky packages out of your builds') }}
          </h2>
          <p class="gl-m-0 gl-max-w-62 gl-leading-20" data-testid="entry-offer-body">
            {{
              s__(
                "DependencyFirewall|The Dependency Firewall checks each package a build installs against your group's policies: malware, vulnerabilities, licenses, deny and allow lists, and more.",
              )
            }}
          </p>
        </div>
        <!-- Anchored to the row, not the button: anchored to the button, the popover and the tooltip
        both rewrite its `title`, and the tooltip is lost after a failed attempt. -->
        <div v-if="canEnable" ref="enableActions" class="gl-flex gl-flex-wrap gl-gap-3">
          <gl-button
            v-gl-tooltip
            :title="
              isEnabling
                ? null
                : s__(
                    'DependencyFirewall|Turns it on with your subscription\'s GitLab Credits. Nothing is denied until a policy merges.',
                  )
            "
            variant="confirm"
            :loading="isEnabling"
            :aria-busy="String(isEnabling)"
            @click="isModalVisible = true"
          >
            {{ s__('DependencyFirewall|Enable with GitLab Credits') }}
          </gl-button>
          <gl-popover
            :target="() => $refs.enableActions"
            :show="isEnabling"
            :title="$options.i18n.enablingTitle"
            placement="bottom"
            triggers="manual"
          >
            {{ $options.i18n.enablingBody }}
          </gl-popover>
        </div>
      </div>
      <common-questions class="gl-basis-48" />
    </section>
    <template v-if="canEnable">
      <!-- GlPopover renders role="tooltip", so this line announces the enabling state. -->
      <div class="gl-sr-only" role="status">
        <template v-if="isEnabling">
          <p>{{ $options.i18n.enablingTitle }}</p>
          <p>{{ $options.i18n.enablingBody }}</p>
        </template>
      </div>
      <enable-with-credits-modal
        :visible="isModalVisible"
        @enable="enable"
        @hide="isModalVisible = false"
      />
    </template>
  </detail-layout>
</template>
