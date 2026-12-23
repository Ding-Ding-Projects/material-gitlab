import { GlLineChart, GlChartSeriesLabel } from '@gitlab/ui/src/charts';
import { merge } from 'lodash-es';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import LineChart from '~/explore/analytics_dashboards/components/visualizations/line_chart.vue';
import { stubComponent } from 'helpers/stub_component';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLE_MODERN,
  CHART_STYLER_INJECTION_KEY,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import {
  CHART_TOOLTIP_TITLE_FORMATTERS,
  NULL_SERIES_ID,
  UNITS,
} from '~/analytics/shared/constants';

describe('LineChart Visualization', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const findLineChart = () => wrapper.findComponent(GlLineChart);
  const findAllChartTooltipItems = () => wrapper.findAllByTestId('chart-tooltip-item');
  const findChartSeriesLabel = (idx = 0) => wrapper.findAllComponents(GlChartSeriesLabel).at(idx);
  const findChartTooltipValue = (idx = 0) => wrapper.findAllByTestId('chart-tooltip-value').at(idx);

  const createWrapper = ({ props = {}, stubs = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(LineChart, {
      propsData: {
        data: [],
        options: {},
        ...props,
      },
      stubs,
      provide,
    });
  };

  describe('when mounted', () => {
    it('should render the line chart with the provided data and option', () => {
      createWrapper({
        props: {
          data: [{ name: 'foo' }],
          options: { yAxis: {}, xAxis: {} },
        },
      });

      expect(findLineChart().props()).toMatchObject({
        data: [{ name: 'foo' }],
        option: { yAxis: {}, xAxis: {} },
        height: 'auto',
      });

      expect(findLineChart().attributes('responsive')).toBe('');
      expect(findLineChart().props().includeLegendAvgMax).toBe(false);
    });

    describe('when the y-axis defines no minimum', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            data: [{ name: 'foo' }],
            options: { yAxis: {}, xAxis: {} },
          },
        });
      });

      it('should add minimum y-axis option', () => {
        expect(findLineChart().props().option).toMatchObject({
          yAxis: { min: 0 },
        });
      });
    });

    describe('with a y-axis valueUnit', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            options: { yAxis: { name: 'Retention', type: 'value', valueUnit: UNITS.PERCENT } },
          },
        });
      });

      it('formats the y-axis labels with the unit, matching the tooltip', () => {
        const { formatter } = findLineChart().props().option.yAxis.axisLabel;

        expect(formatter(0.75)).toBe('75.0%');
      });

      it('does not pass `valueUnit` through as an ECharts option', () => {
        expect(findLineChart().props().option.yAxis).not.toHaveProperty('valueUnit');
      });
    });

    it('can toggle the average / max values', () => {
      createWrapper({ props: { options: { includeLegendAvgMax: true } } });

      expect(findLineChart().props().includeLegendAvgMax).toBe(true);
    });

    it('does not pass `tooltip` option to chart options', () => {
      createWrapper({ props: { options: { tooltip: { description: 'Panel tooltip' } } } });

      expect(findLineChart().props().option).not.toHaveProperty('tooltip');
    });
  });

  describe('chart styling', () => {
    const data = [
      {
        name: 'Retention',
        data: [
          ['Mon', 0.75],
          ['Tue', null],
        ],
      },
    ];
    const axisFormatter = (value) => `${value} retained`;
    const options = {
      animation: false,
      xAxis: { axisTick: { show: true } },
      yAxis: { min: -1, valueUnit: UNITS.PERCENT, axisLabel: { formatter: axisFormatter } },
      tooltip: { description: 'Panel tooltip' },
    };
    const panelOption = {
      animation: false,
      xAxis: { axisTick: { show: true } },
      yAxis: { min: -1, axisLabel: { formatter: axisFormatter } },
    };
    const modernStyler = createStyler(CHART_STYLE_MODERN);

    const createStyledWrapper = (style, props = { data, options }) =>
      createWrapper({ props, provide: { [CHART_STYLER_INJECTION_KEY]: createStyler(style) } });

    it('merges the modern theme underneath the panel options and styles the series', () => {
      createStyledWrapper(CHART_STYLE_MODERN);

      expect(findLineChart().props()).toMatchObject({
        data: modernStyler.lineSeries(data),
        option: merge({}, modernStyler.chartOption('line'), panelOption),
      });
      expect(findLineChart().props('option')).not.toHaveProperty('tooltip');
      expect(findLineChart().props('option').yAxis).not.toHaveProperty('valueUnit');
    });

    it('preserves the default axis minimum and unit formatter with the modern theme', () => {
      createStyledWrapper(CHART_STYLE_MODERN, { options: { yAxis: { valueUnit: UNITS.PERCENT } } });

      const { min, axisLabel } = findLineChart().props('option').yAxis;
      expect(min).toBe(0);
      expect(axisLabel.formatter(0.75)).toBe('75.0%');
    });

    it('remounts the modern chart only after the series names change', async () => {
      createStyledWrapper(CHART_STYLE_MODERN);
      const chart = findLineChart().vm;

      await wrapper.setProps({ data: [{ ...data[0], data: [['Mon', 0.5]] }] });
      expect(findLineChart().vm).toBe(chart);

      await wrapper.setProps({ data: [{ ...data[0], name: 'Duo Chat' }] });
      expect(findLineChart().vm).not.toBe(chart);
    });

    it('keeps the original data, options, and chart instance in classic mode', async () => {
      createStyledWrapper(CHART_STYLE_CLASSIC);
      const chart = findLineChart().vm;

      expect(findLineChart().props('data')).toBe(data);
      expect(findLineChart().props('option')).toEqual(panelOption);

      await wrapper.setProps({ data: [] });
      expect(findLineChart().vm).toBe(chart);
    });

    it('passes numeric gaps to the legend without turning them into zeroes', () => {
      createStyledWrapper(CHART_STYLE_MODERN, { data, options: { includeLegendAvgMax: true } });

      expect(findLineChart().props('includeLegendAvgMax')).toBe(true);
      expect(findLineChart().props('data')[0].data).toEqual([
        ['Mon', 0.75],
        ['Tue', NaN],
      ]);
    });

    it('omits legend statistics if a modern series contains only gaps', () => {
      createStyledWrapper(CHART_STYLE_MODERN, {
        data: [{ name: 'Retention', data: [['Mon', null]] }],
        options: { includeLegendAvgMax: true },
      });

      expect(findLineChart().props('includeLegendAvgMax')).toBe(false);
    });
  });

  describe('chart tooltip', () => {
    const mockSeries1 = {
      seriesIndex: 0,
      seriesId: 'deployment_frequency',
      seriesName: 'Deployment Frequency',
      value: ['May', 10],
      color: 'red',
    };

    const mockSeries2 = {
      seriesIndex: 1,
      seriesId: 'change_failure_rate',
      seriesName: 'Change Failure Rate',
      value: ['2023-11-12T17:43:11.987', 1],
      color: 'green',
    };

    const mockSeries3 = {
      seriesIndex: 2,
      seriesId: 'time_to_restore_service',
      seriesName: 'Time to restore service',
      value: ['June', 50],
      color: 'yellow',
    };

    const mockSeries4 = {
      seriesIndex: 3,
      seriesId: 'lead_time_for_changes',
      seriesName: 'Lead time for changes',
      value: ['July', 5328],
      color: 'yellow',
    };

    const mockSeries5 = {
      seriesIndex: 4,
      seriesId: 'contributions',
      seriesName: 'Contributions',
      value: ['August', 'No data'],
      color: 'yellow',
    };

    describe('default', () => {
      it.each([mockSeries1, mockSeries2, mockSeries3, mockSeries4, mockSeries5])(
        'should render formatted tooltip',
        (series) => {
          createWrapper({
            stubs: {
              GlLineChart: stubComponent(GlLineChart, {
                data() {
                  const title = series.value.at(0);
                  return { title, params: { seriesData: [series] } };
                },
                template: `<div>
                          <slot name="tooltip-title" :title="title" :params="params"></slot>
                          <slot name="tooltip-content" :params="params"></slot>
                        </div>`,
              }),
            },
          });

          expect(findLineChart().element).toMatchSnapshot();
        },
      );
    });

    it.each([false, true])(
      'shows No data for a modern chart gap (legend statistics: %s)',
      (includeLegendAvgMax) => {
        createWrapper({
          props: {
            data: [
              {
                name: mockSeries1.seriesName,
                data: [
                  ['April', 10],
                  ['May', null],
                ],
              },
            ],
            options: { includeLegendAvgMax, chartTooltip: { valueUnit: UNITS.PER_DAY } },
          },
          provide: { [CHART_STYLER_INJECTION_KEY]: createStyler(CHART_STYLE_MODERN) },
          stubs: {
            GlLineChart: stubComponent(GlLineChart, {
              computed: {
                params() {
                  const [series] = this.data;
                  return {
                    seriesData: [
                      { ...mockSeries1, value: series.data[1], color: series.itemStyle.color },
                    ],
                  };
                },
              },
              template: '<div><slot name="tooltip-content" :params="params" /></div>',
            }),
          },
        });

        expect(findChartTooltipValue().text()).toBe('No data');
        expect(findChartSeriesLabel().props('color')).toBe(
          createStyler(CHART_STYLE_MODERN).color(0),
        );
      },
    );

    describe('with options defined', () => {
      describe('valueUnit', () => {
        it.each`
          series         | valueUnit              | expectedValue
          ${mockSeries1} | ${UNITS.PER_DAY}       | ${'10 /day'}
          ${mockSeries2} | ${UNITS.PERCENT}       | ${'100.0%'}
          ${mockSeries3} | ${UNITS.DAYS}          | ${'50 days'}
          ${mockSeries4} | ${UNITS.TIME_INTERVAL} | ${'1.5 hours'}
        `('should render tooltip with humanized value', ({ series, valueUnit, expectedValue }) => {
          createWrapper({
            props: {
              options: {
                chartTooltip: { valueUnit },
              },
            },
            stubs: {
              GlLineChart: stubComponent(GlLineChart, {
                data() {
                  return { params: { seriesData: [series] } };
                },
                template: `<div>
                          <slot name="tooltip-content" :params="params"></slot>
                        </div>`,
              }),
            },
          });

          expect(findChartTooltipValue().text()).toBe(expectedValue);
        });
      });

      describe('titleFormatter', () => {
        it('should render formatted tooltip title', () => {
          createWrapper({
            props: {
              options: {
                chartTooltip: { titleFormatter: CHART_TOOLTIP_TITLE_FORMATTERS.DATE },
              },
            },
            stubs: {
              GlLineChart: stubComponent(GlLineChart, {
                data() {
                  return {
                    title: '2023-11-12T17:43:11.987 (xAxisName)',
                    params: { seriesData: [mockSeries2] },
                  };
                },
                template: `<div>
                          <slot name="tooltip-title" :title="title" :params="params"></slot>
                        </div>`,
              }),
            },
          });

          expect(wrapper.findByText('Nov 12, 2023').exists()).toBe(true);
        });
      });
    });

    describe('with null series', () => {
      const seriesData = [
        mockSeries1,
        {
          seriesIndex: 1,
          seriesId: NULL_SERIES_ID,
          seriesName: 'No deployments in this period',
          value: ['2023-11-12', 10],
          color: 'gray',
        },
      ];

      it('should not render null series in tooltip', () => {
        createWrapper({
          stubs: {
            GlLineChart: stubComponent(GlLineChart, {
              data() {
                return { params: { seriesData } };
              },
              template: `<div>
                          <slot name="tooltip-content" :params="params"></slot>
                        </div>`,
            }),
          },
        });

        expect(findAllChartTooltipItems()).toHaveLength(1);
        expect(findChartSeriesLabel().text()).toBe('Deployment Frequency');
        expect(findChartTooltipValue().text()).toBe('10');
      });
    });
  });
});
