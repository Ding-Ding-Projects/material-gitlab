<script>
import { GlLink, GlModal } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import { __, s__ } from '~/locale';

export default {
  name: 'EnableWithCreditsModal',
  components: { GlLink, GlModal },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['enable', 'hide'],
  computed: {
    actionPrimary() {
      return {
        text: s__('DependencyFirewall|Enable Dependency Firewall'),
        attributes: { variant: 'confirm' },
      };
    },
    actionCancel() {
      return { text: __('Cancel') };
    },
  },
  docsPath: helpPagePath('user/application_security/dependency_firewall/_index'),
};
</script>

<template>
  <gl-modal
    modal-id="dependency-firewall-enable-with-credits-modal"
    :visible="visible"
    :title="s__('DependencyFirewall|Enable Dependency Firewall with GitLab Credits')"
    :action-primary="actionPrimary"
    :action-cancel="actionCancel"
    no-focus-on-show
    @primary="$emit('enable')"
    @hidden="$emit('hide')"
  >
    <p>
      {{
        s__(
          'DependencyFirewall|You pay for Dependency Firewall through GitLab Credits. Usage across all projects and subgroups is combined.',
        )
      }}
    </p>
    <ul>
      <li>
        {{
          s__(
            'DependencyFirewall|Dependency Firewall uses GitLab Credits for each unique artifact it checks in a month. Each package version counts once a month, however often builds install it.',
          )
        }}
      </li>
      <li>
        {{ s__('DependencyFirewall|Credits are drawn from your Monthly Commitment Pool first.') }}
      </li>
    </ul>
    <p class="gl-mb-0">
      <gl-link :href="$options.docsPath" target="_blank">
        {{ s__('DependencyFirewall|How does Dependency Firewall use GitLab Credits?') }}
      </gl-link>
    </p>
  </gl-modal>
</template>
