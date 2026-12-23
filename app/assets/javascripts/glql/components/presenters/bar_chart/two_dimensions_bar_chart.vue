<script>
import { GlBarChart } from '@gitlab/ui/src/charts';
import { merge } from 'lodash-es';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLER_INJECT,
  EMPTY_VALUE,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import { withSeriesColors } from '~/explore/analytics_dashboards/components/visualizations/styled_chart_tooltip';
import { DISPLAY_TYPES } from '../../../constants';
import {
  buildStackedByDimension,
  dimensionLabelFormatter,
  pageOfStacked,
  tooltipContentFromParams,
  tooltipTitleFromParams,
  baseFieldKeyOf,
  labelWithParameter,
} from '../../../utils/chart_data';
import { formatterFor, axisFormatterFor, dimensionAxisTitleFor } from '../../../utils/value_format';
import FormattedTooltipContent from '../chart/formatted_tooltip_content.vue';
import { barCategoryAxisOptions, barChartHeightFor } from './bar_chart_options';

export default {
  name: 'TwoDimensionsBarChart',
  components: { GlBarChart, FormattedTooltipContent },
  inject: {
    getVisualizationTitle: { default: () => () => '' },
    styler: CHART_STYLER_INJECT,
  },
  props: {
    data: {
      required: true,
      type: Object,
    },
    primaryDimension: {
      required: true,
      type: Object,
    },
    secondaryDimension: {
      required: true,
      type: Object,
    },
    metric: {
      required: true,
      type: Object,
    },
    showAxisTitles: {
      required: false,
      type: Boolean,
      default: true,
    },
    page: {
      required: false,
      type: Number,
      default: 0,
    },
    // How many groups each page shows. Null shows them all.
    pageSize: {
      required: false,
      type: Number,
      default: null,
    },
  },
  computed: {
    visualizationTitle() {
      return this.getVisualizationTitle();
    },
    styled() {
      return this.styler.name !== CHART_STYLE_CLASSIC;
    },
    chart() {
      const stacked = buildStackedByDimension({
        nodes: this.data.nodes,
        primaryDim: this.primaryDimension,
        secondaryDim: this.secondaryDimension,
        metric: this.metric,
        missingValue: null,
      });

      return pageOfStacked(stacked, this.page, this.pageSize);
    },
    // GlBarChart has no `group-by` prop (unlike GlStackedColumnChart) and no
    // custom tooltip title logic of its own — it relies on the shared
    // ChartTooltip's default, which reads the category label out of each
    // point's own tuple. So, unlike columnChart's two-dimension case (which
    // can pass plain numbers plus a separate category list), each point here
    // must carry its own `[value, categoryLabel]` tuple, matching the
    // single-dimension bar chart's convention.
    chartData() {
      return Object.fromEntries(
        this.chart.bars.map(({ name, data }) => [
          name,
          data.map((value, i) => [value, this.chart.groups[i]]),
        ]),
      );
    },
    chartKey() {
      return this.styled ? this.styler.chartKey(Object.keys(this.chartData)) : CHART_STYLE_CLASSIC;
    },
    styledData() {
      return this.styler.barSeries(this.chartData, { stacked: true });
    },
    metricFormatter() {
      return formatterFor(baseFieldKeyOf(this.metric));
    },
    metricAxisFormatter() {
      return axisFormatterFor(baseFieldKeyOf(this.metric));
    },
    // The tooltip keeps naming the dimensions even when the axis titles are
    // hidden, since it is the only place the grouping is spelled out then.
    dimensionAxisTitle() {
      return dimensionAxisTitleFor(this.primaryDimension, this.secondaryDimension);
    },
    yAxisTitle() {
      return this.showAxisTitles ? this.dimensionAxisTitle : '';
    },
    categoryFormatter() {
      return dimensionLabelFormatter(this.data.nodes, this.primaryDimension);
    },
    xAxisTitle() {
      return this.showAxisTitles ? labelWithParameter(this.metric) : '';
    },
    chartHeight() {
      return barChartHeightFor(this.chart.groups.length, { axisTitle: this.showAxisTitles });
    },
    chartOptions() {
      return {
        ...barCategoryAxisOptions(
          this.chart.groups.map((group) => this.categoryFormatter(group)),
          {
            formatter: this.categoryFormatter,
            axisTitle: this.showAxisTitles,
          },
        ),
        xAxis: { axisLabel: { formatter: this.metricAxisFormatter } },
      };
    },
    styledOptions() {
      return merge({}, this.styler.chartOption('bar'), this.chartOptions);
    },
  },
  methods: {
    formatTooltipValue(_label, value) {
      return this.metricFormatter(value);
    },
    // Omit padded pairs from both classic and styled stacks without hiding genuine zeros.
    contentFromParams(params) {
      const seriesData = params?.seriesData?.filter(
        ({ value }) => value?.[0] != null && value[0] !== EMPTY_VALUE,
      );
      const filteredParams = { ...params, seriesData };
      const tooltipParams = this.styled
        ? withSeriesColors(filteredParams, this.styler, { horizontal: true })
        : filteredParams;
      return tooltipContentFromParams(tooltipParams, DISPLAY_TYPES.BAR_CHART);
    },
    tooltipTitle(params) {
      return tooltipTitleFromParams(params, {
        formatLabel: this.categoryFormatter,
        axisName: this.dimensionAxisTitle,
        displayType: DISPLAY_TYPES.BAR_CHART,
      });
    },
  },
};
</script>

<template>
  <gl-bar-chart
    :key="chartKey"
    :data="styled ? styledData : chartData"
    :option="styled ? styledOptions : chartOptions"
    :accessible-title="visualizationTitle"
    presentation="stacked"
    :height="chartHeight"
    :x-axis-title="xAxisTitle"
    :y-axis-title="yAxisTitle"
  >
    <template #tooltip-title="{ params }">{{ tooltipTitle(params) }}</template>
    <template #tooltip-content="{ params }">
      <formatted-tooltip-content
        :content="contentFromParams(params)"
        :format-value="formatTooltipValue"
      />
    </template>
  </gl-bar-chart>
</template>
