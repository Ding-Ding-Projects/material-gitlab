import emptyDashboardSvgPath from '@gitlab/svgs/dist/illustrations/empty-state/empty-dashboard-md.svg?url';
import {
  PAGINATION_SORT_DIRECTION_DESC,
  PAGINATION_SORT_FIELD_DURATION,
  PAGINATION_SORT_FIELD_END_EVENT,
} from '../constants';
import StageTable from './stage_table.vue';

export default {
  component: StageTable,
  title: 'analytics/cycle_analytics/components/stage_table',
};

const Template = (args, { argTypes }) => ({
  components: { StageTable },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-p-5">
      <stage-table v-bind="$props" />
    </div>`,
});

const issueStage = {
  id: 'issue',
  title: 'Issue',
  name: 'issue',
  legend: '',
  description: 'Time before an issue gets scheduled',
  value: null,
};

const createEvent = ({ iid, title, path, totalTime, ...rest }) => ({
  title,
  iid,
  url: `/gitlab-org/gitlab/-/${path}/${iid}`,
  projectPath: 'gitlab',
  namespaceFullPath: 'gitlab-org',
  createdAt: '2 days ago',
  author: { name: 'Alex Doe', path: '/alex' },
  totalTime,
  endEventTimestamp: 'about 1 hour ago',
  ...rest,
});

const issueEvents = [
  createEvent({ iid: '1', title: 'Fix login redirect', path: 'issues', totalTime: { days: 2 } }),
  createEvent({ iid: '2', title: 'Update docs', path: 'issues', totalTime: { hours: 5 } }),
  createEvent({ iid: '3', title: 'Add dark mode', path: 'issues', totalTime: { mins: 30 } }),
];

const mergeRequestEvents = [
  createEvent({
    iid: '1',
    title: 'Fix login redirect',
    path: 'merge_requests',
    totalTime: { days: 2 },
  }),
  createEvent({ iid: '2', title: 'Update docs', path: 'merge_requests', totalTime: { hours: 5 } }),
  createEvent({
    iid: '3',
    title: 'Add dark mode',
    path: 'merge_requests',
    totalTime: { mins: 30 },
  }),
];

const defaultArgs = {
  selectedStage: issueStage,
  isLoading: false,
  stageEvents: issueEvents,
  noDataSvgPath: emptyDashboardSvgPath,
};

const paginationArgs = {
  ...defaultArgs,
  stageCount: 25,
  pagination: {
    page: 1,
    hasNextPage: true,
    sort: PAGINATION_SORT_FIELD_END_EVENT,
    direction: PAGINATION_SORT_DIRECTION_DESC,
  },
};

export const IssueEvents = Template.bind({});
IssueEvents.args = { ...defaultArgs, stageCount: 3 };

export const MergeRequestEvents = Template.bind({});
MergeRequestEvents.args = { ...defaultArgs, stageEvents: mergeRequestEvents, stageCount: 3 };

export const WithProjectNames = Template.bind({});
WithProjectNames.args = {
  ...defaultArgs,
  includeProjectName: true,
  stageEvents: issueEvents.map((event) => ({ ...event, namespaceFullPath: 'gitlab-org/subgroup' })),
};

export const WithPagination = Template.bind({});
WithPagination.args = paginationArgs;

export const WithPreviousPage = Template.bind({});
WithPreviousPage.args = {
  ...paginationArgs,
  pagination: { ...paginationArgs.pagination, page: 2 },
};

export const SortedByDuration = Template.bind({});
SortedByDuration.args = {
  ...paginationArgs,
  pagination: {
    ...paginationArgs.pagination,
    sort: PAGINATION_SORT_FIELD_DURATION,
    direction: PAGINATION_SORT_DIRECTION_DESC,
  },
};

export const NotSortable = Template.bind({});
NotSortable.args = { ...paginationArgs, sortable: false };

export const Empty = Template.bind({});
Empty.args = { ...defaultArgs, stageEvents: [] };

export const EmptyWithCustomMessage = Template.bind({});
EmptyWithCustomMessage.args = {
  ...defaultArgs,
  stageEvents: [],
  emptyStateTitle: 'No issues found',
  emptyStateMessage: 'Try adjusting the date range or filters.',
};

export const Loading = Template.bind({});
Loading.args = { ...defaultArgs, isLoading: true, stageEvents: [] };
