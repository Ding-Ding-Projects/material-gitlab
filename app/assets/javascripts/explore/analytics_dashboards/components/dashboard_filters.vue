<script>
import { defineAsyncComponent } from 'vue';
import DateRangeFilter from './date_range_filter.vue';
import FilteredSearchFilter from './filtered_search_filter.vue';
import ScopePicker from './scope_picker.vue';
import { DATE_RANGE_OPTION_LAST_30_DAYS } from './constants';
import dashboardFilterThemeMixin from './dashboard_filter_theme_mixin';

// Stands in for the filter when its chunk fails to load, so the page stops waiting for it.
const unavailableWorkforceUnitFilter = (error) => ({
  name: 'WorkforceUnitFilterUnavailable',
  mounted() {
    this.$emit('error', error);
  },
  render: () => null,
});

const loadWorkforceUnitFilter = () =>
  import('ee_component/explore/analytics_dashboards/components/workforce_unit_filter.vue').catch(
    unavailableWorkforceUnitFilter,
  );

export default {
  name: 'DashboardFilters',
  components: {
    WorkforceUnitFilter: defineAsyncComponent(loadWorkforceUnitFilter),
    DateRangeFilter,
    FilteredSearchFilter,
    ScopePicker,
  },
  mixins: [dashboardFilterThemeMixin],
  props: {
    dashboardFilters: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    scopePaths: {
      type: Array,
      required: false,
      default: () => [],
    },
    // Selected workforce unit GIDs.
    workforceUnits: {
      type: Array,
      required: false,
      default: () => [],
    },
    // The units a previous load of the workforce unit filter listed, reused when it remounts.
    workforceUnitsLoaded: {
      type: Array,
      required: false,
      default: null,
    },
    // Changed to remount the workforce unit filter, which checks a selection when it is created.
    workforceUnitFilterKey: {
      type: Number,
      required: false,
      default: 0,
    },
    // The range the page resolved for this load from the URL. The date
    // filter owns its selection after mount, so this only seeds it.
    dateRangeFilter: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    searchFilters: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    // The tokens look up users, labels and milestones in the selected namespace.
    hasNamespace: {
      type: Boolean,
      required: false,
      default: false,
    },
    // EE decides it, from the user's organization-wide analytics permissions.
    showOrganization: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: [
    'set-date-range',
    'set-scope',
    'set-search-filters',
    'set-workforce-units',
    'workforce-units-ready',
    'workforce-units-loaded',
    'workforce-units-error',
    'ready',
    'error',
    'no-qualifying-groups',
  ],
  computed: {
    scopeConfig() {
      return this.dashboardFilters?.scope ?? {};
    },
    showScopePicker() {
      return this.scopeConfig.enabled !== false;
    },
    scopeMultiSelect() {
      return this.scopeConfig.multiSelect === true;
    },
    scopeRequirePermissions() {
      return this.scopeConfig.requirePermissions ?? [];
    },
    scopeRequireDuoAgentPlatform() {
      return this.scopeConfig.requireDuoAgentPlatform === true;
    },
    showWorkforceUnitFilter() {
      return this.dashboardFilters?.workforceUnit?.enabled === true;
    },
    dateRangeConfig() {
      return this.dashboardFilters?.dateRange ?? {};
    },
    showDateRangeFilter() {
      return this.dateRangeConfig.enabled !== false;
    },
    dateRangeDefaultOption() {
      return this.dateRangeConfig.defaultOption ?? DATE_RANGE_OPTION_LAST_30_DAYS;
    },
    dateRangeOptions() {
      return this.dateRangeConfig.options;
    },
    dateRangeLimit() {
      return this.dateRangeConfig.numberOfDaysLimit ?? 0;
    },
    filteredSearchConfig() {
      return this.dashboardFilters?.filteredSearch ?? {};
    },
    // Off unless enabled, unlike the scope and date range filters.
    showFilteredSearch() {
      return this.filteredSearchConfig.enabled === true;
    },
    dateRangeSelectedOption() {
      return this.dateRangeFilter.dateRangeOption ?? this.dateRangeDefaultOption;
    },
    // The date range filter groups these toggles with its own, so only its dates can wrap.
    toggleGroup() {
      if (!this.showDateRangeFilter) {
        return {
          is: 'div',
          attrs: { class: this.filterGroupClasses, 'data-testid': 'dashboard-filters-toggles' },
          listeners: {},
        };
      }

      return {
        is: 'date-range-filter',
        attrs: {
          defaultOption: this.dateRangeSelectedOption,
          startDate: this.dateRangeFilter.startDate || null,
          endDate: this.dateRangeFilter.endDate || null,
          options: this.dateRangeOptions,
          dateRangeLimit: this.dateRangeLimit,
          joinParentRow: true,
        },
        listeners: { change: (range) => this.$emit('set-date-range', range) },
      };
    },
  },
  mounted() {
    // Call ready immediately if the scope picker is disabled
    if (!this.showScopePicker) this.$emit('ready');
  },
};
</script>
<template>
  <div
    data-testid="dashboard-filters"
    role="group"
    :aria-label="s__('AnalyticsDashboards|Dashboard filters')"
    class="gl-flex gl-min-w-0 gl-flex-col gl-gap-5 md:gl-gap-3"
    :class="{ 'gl-grow': showFilteredSearch }"
  >
    <div
      class="gl-flex gl-flex-col gl-gap-5 md:gl-flex-row md:gl-flex-wrap md:gl-gap-3"
      data-testid="dashboard-filters-row"
    >
      <component :is="toggleGroup.is" v-bind="toggleGroup.attrs" v-on="toggleGroup.listeners">
        <component
          :is="filterWrapper"
          v-if="showScopePicker"
          class="gl-mb-0 md:gl-min-w-0"
          :label="softChrome ? null : s__('AnalyticsDashboards|Scope')"
        >
          <scope-picker
            :multi-select="scopeMultiSelect"
            :require-permissions="scopeRequirePermissions"
            :require-duo-agent-platform="scopeRequireDuoAgentPlatform"
            :show-organization="showOrganization"
            :initial-paths="scopePaths"
            @change="$emit('set-scope', $event)"
            @ready="$emit('ready')"
            @error="$emit('error', $event)"
            @no-qualifying-groups="$emit('no-qualifying-groups')"
          />
        </component>
        <workforce-unit-filter
          v-if="showWorkforceUnitFilter"
          :key="workforceUnitFilterKey"
          :value="workforceUnits"
          :preloaded="workforceUnitsLoaded"
          @input="$emit('set-workforce-units', $event)"
          @ready="(...args) => $emit('workforce-units-ready', ...args)"
          @loaded="$emit('workforce-units-loaded', $event)"
          @error="(...args) => $emit('workforce-units-error', ...args)"
        />
      </component>
    </div>
    <filtered-search-filter
      v-if="showFilteredSearch && hasNamespace"
      class="gl-min-w-0"
      :options="filteredSearchConfig.options"
      :initial-filter-value="searchFilters"
      branches-from-merge-requests
      @change="$emit('set-search-filters', $event)"
    />
  </div>
</template>
