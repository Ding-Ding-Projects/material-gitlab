<script>
import { GlLineChart, GlChartSeriesLabel } from '@gitlab/ui/src/charts';
import { merge, omit } from 'lodash-es';

import { CHART_STYLE_CLASSIC, CHART_STYLER_INJECT, EMPTY_VALUE } from './chart_styles';
import {
  formatChartTooltipTitle,
  formatVisualizationTooltipTitle,
  formatVisualizationValue,
  humanizeChartTooltipValue,
  removeNullSeries,
} from './utils';

export default {
  name: 'LineChart',
  components: {
    GlLineChart,
    GlChartSeriesLabel,
  },
  inject: { styler: CHART_STYLER_INJECT },
  props: {
    data: {
      type: Array,
      required: false,
      default: () => [],
    },
    options: {
      type: Object,
      required: false,
      default: () => ({}),
    },
  },
  computed: {
    styled() {
      return this.styler.name !== CHART_STYLE_CLASSIC;
    },
    chartData() {
      if (!this.styled) return this.data;

      const series = this.styler.lineSeries(this.data);
      if (!this.options.includeLegendAvgMax) return series;

      // The legend skips NaN, but includes the string gap in its calculations.
      return series.map((entry) => ({
        ...entry,
        data: entry.data.map(([x, y]) => [x, y === EMPTY_VALUE ? NaN : y]),
      }));
    },
    chartKey() {
      return this.styled
        ? this.styler.chartKey(this.data.map(({ name }) => name))
        : CHART_STYLE_CLASSIC;
    },
    includeLegendAvgMax() {
      if (!this.options.includeLegendAvgMax) return false;
      if (!this.styled) return true;

      // The inline legend can't summarize a series containing only gaps.
      return !this.chartData.some(
        ({ data }) => data.length && data.every(([, y]) => Number.isNaN(y)),
      );
    },
    fullOptions() {
      const unit = this.options.yAxis?.valueUnit;
      const base = {
        yAxis: {
          min: 0,
          ...(unit && {
            axisLabel: {
              formatter: (value) => humanizeChartTooltipValue({ unit, value }),
            },
          }),
        },
      };

      // Exclude `tooltip` to prevent ECharts from rendering default tooltip, and
      // `yAxis.valueUnit` since it is our own concept, not an ECharts option.
      const options = omit(this.options, ['tooltip', 'yAxis.valueUnit']);
      return this.styled
        ? merge({}, this.styler.chartOption('line'), base, options)
        : merge(base, options);
    },
  },
  methods: {
    formatTooltipTitle(title, params) {
      const { chartTooltip: { titleFormatter: formatter } = {} } = this.options;

      if (formatter) {
        const xAxisValue = params?.seriesData?.at(0)?.value?.at(0);

        return formatChartTooltipTitle({ title, value: xAxisValue, formatter });
      }

      return formatVisualizationTooltipTitle(title, params);
    },
    formatTooltipValue(tooltipData) {
      const [, value] = tooltipData;
      const { chartTooltip: { valueUnit: unit } = {} } = this.options;

      if (this.styled && (value === EMPTY_VALUE || Number.isNaN(value))) {
        return humanizeChartTooltipValue({ unit, value: null });
      }

      if (unit) {
        return humanizeChartTooltipValue({ unit, value });
      }

      return formatVisualizationValue(value);
    },
    tooltipData(params) {
      if (!params) return [];

      return removeNullSeries(params.seriesData);
    },
  },
};
</script>

<template>
  <gl-line-chart
    :key="chartKey"
    :data="chartData"
    :option="fullOptions"
    :include-legend-avg-max="includeLegendAvgMax"
    height="auto"
    responsive
    class="gl-overflow-hidden"
    data-testid="dashboard-visualization-line-chart"
  >
    <template #tooltip-title="{ title, params }"> {{ formatTooltipTitle(title, params) }}</template>
    <template #tooltip-content="{ params }">
      <div
        v-for="{ seriesId, seriesName, color, value } in tooltipData(params)"
        :key="seriesId"
        data-testid="chart-tooltip-item"
        class="gl-flex gl-min-w-30 gl-justify-between gl-leading-24"
      >
        <gl-chart-series-label class="gl-mr-7 gl-text-sm" :color="color">{{
          seriesName
        }}</gl-chart-series-label>
        <span class="gl-font-bold" data-testid="chart-tooltip-value">{{
          formatTooltipValue(value)
        }}</span>
      </div>
    </template>
  </gl-line-chart>
</template>
