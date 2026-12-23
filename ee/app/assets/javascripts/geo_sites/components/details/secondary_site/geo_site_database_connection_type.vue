<script>
import { GlPopover } from '@gitlab/ui';
import { DB_CONNECTION_TYPE_UI } from 'ee/geo_sites/constants';
import HelpIcon from '~/vue_shared/components/help_icon/help_icon.vue';

export default {
  name: 'GeoSiteDatabaseConnectionType',
  components: {
    GlPopover,
    HelpIcon,
  },
  props: {
    site: {
      type: Object,
      required: true,
    },
  },
  computed: {
    databaseConnectionTypeUi() {
      return this.site.logicalReplicationEnabled
        ? DB_CONNECTION_TYPE_UI.logical
        : DB_CONNECTION_TYPE_UI.streaming;
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-items-center">
    <span class="gl-font-bold" data-testid="database-connection-type-text">{{
      databaseConnectionTypeUi.text
    }}</span>
    <help-icon ref="databaseConnectionType" class="gl-ml-2" />
    <gl-popover
      :target="() => $refs.databaseConnectionType && $refs.databaseConnectionType.$el"
      placement="top"
      triggers="hover focus"
    >
      <p class="gl-text-base">
        {{ s__("Geo|How this site's database replicates from the primary site's database") }}
      </p>
    </gl-popover>
  </div>
</template>
