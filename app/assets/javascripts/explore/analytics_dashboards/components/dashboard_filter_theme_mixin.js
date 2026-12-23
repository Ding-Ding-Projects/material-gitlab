import { GlFormGroup } from '@gitlab/ui';
import { CHART_STYLER_INJECT } from './visualizations/chart_styles';

export default {
  inject: {
    styler: CHART_STYLER_INJECT,
  },
  computed: {
    softChrome() {
      return this.styler.softChrome;
    },
    // The modern theme puts the label inside the toggle, so it drops the form group.
    filterWrapper() {
      return this.softChrome ? 'div' : GlFormGroup;
    },
    // Filter toggles stack below md and share one row above it, joined in the modern theme.
    filterGroupClasses() {
      return [
        'gl-flex gl-flex-col gl-gap-5 md:gl-min-w-0 md:gl-flex-row',
        this.softChrome ? 'dashboard-filter-group md:gl-gap-0' : 'md:gl-gap-3',
      ];
    },
  },
};
