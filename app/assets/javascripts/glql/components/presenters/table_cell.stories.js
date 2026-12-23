import {
  dashboardThemeArgTypes,
  withDashboardTheme,
} from '~/explore/analytics_dashboards/stories_decorators';
import TableCellPresenter from './table_cell.vue';

const METRIC_FIELD = {
  key: 'totalCount',
  name: 'totalCount',
  label: 'Total count',
  type: 'metric',
};
const GROUP_FIELD = { key: 'group', name: 'group', label: 'Group', type: 'dimension' };
const PROJECT_FIELD = { key: 'project', name: 'project', label: 'Project', type: 'dimension' };

export default {
  component: TableCellPresenter,
  title: 'glql/components/presenters/table_cell',
  decorators: [withDashboardTheme()],
  argTypes: {
    ...dashboardThemeArgTypes,
    item: { control: false, description: 'The row the cell belongs to.' },
    field: {
      control: false,
      description: 'The column spec: `key`, `type` and optional `parameters`.',
    },
    source: {
      control: 'text',
      description: 'Query data source. Decides whether a null project gets a hint.',
    },
    truncate: {
      control: 'boolean',
      description: "Cuts the value off at the column's edge, for a column with a fixed width.",
    },
  },
};

const Template = (args, { argTypes }) => ({
  components: { TableCellPresenter },
  props: Object.keys(argTypes),
  template: `<table-cell-presenter
    :item="item"
    :field="field"
    :source="source"
    :truncate="truncate"
  />`,
});

export const NormalValue = Template.bind({});
NormalValue.args = {
  field: METRIC_FIELD,
  item: { totalCount: 12345 },
  source: '',
  truncate: false,
};

// A metric the user may not read comes back null, and shows a dash rather than a zero.
export const MetricWithoutValue = Template.bind({});
MetricWithoutValue.args = {
  ...NormalValue.args,
  item: { totalCount: null },
};

// A null group is a real bucket, so it is named and gets a hint. Depth defaults to 1.
export const NullGroupDimension = Template.bind({});
NullGroupDimension.args = {
  field: GROUP_FIELD,
  item: { group: null },
  source: 'DuoWorkflows',
  truncate: false,
};

// At depth 2 the null bucket holds the top-level group's own items.
export const NullGroupDimensionDepthTwo = Template.bind({});
NullGroupDimensionDepthTwo.args = {
  ...NullGroupDimension.args,
  field: { ...GROUP_FIELD, parameters: { depth: '2' } },
};

// A run can happen outside any project for this source, so the hint explains the null.
export const NullProjectDimension = Template.bind({});
NullProjectDimension.args = {
  field: PROJECT_FIELD,
  item: { project: null },
  source: 'DuoWorkflows',
  truncate: false,
};

// A text field is used because project cells truncate their own name and never overflow.
export const TruncatedCell = Template.bind({});
TruncatedCell.args = {
  field: { key: 'reference', name: 'reference', label: 'Reference' },
  item: { reference: 'gitlab-org/platform/some-very-long-subgroup-name/another-project#123456' },
  source: '',
  truncate: true,
};
TruncatedCell.decorators = [() => ({ template: '<div class="gl-w-20"><story /></div>' })];
