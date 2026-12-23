import createMockApollo from 'helpers/mock_apollo_helper';
import { withVuexStore } from 'storybook_addons/vuex_store';
import filters from '~/vue_shared/components/filtered_search_bar/store/modules/filters';
import {
  DATE_RANGE_CUSTOM_VALUE,
  DATE_RANGE_LAST_30_DAYS_VALUE,
  DATE_RANGE_MIN_DATE,
  LAST_30_DAYS,
} from '~/analytics/shared/constants';
import { getCurrentUtcDate, nDaysBefore } from '~/lib/utils/datetime_utility';
import getProjects from '../../shared/graphql/projects.query.graphql';
import ValueStreamFilters from './value_stream_filters.vue';

export default {
  component: ValueStreamFilters,
  title: 'analytics/cycle_analytics/components/value_stream_filters',
  decorators: [withVuexStore],
};

const defaultApolloProvider = createMockApollo([
  [
    getProjects,
    () => ({
      data: { group: { id: 'fake-groups', projects: { nodes: [] } } },
    }),
  ],
]);

const createStory = (apolloProvider = defaultApolloProvider) => {
  return (args, { argTypes, createVuexStore }) => ({
    components: { ValueStreamFilters },
    apolloProvider,
    store: createVuexStore({
      modules: { filters },
    }),
    props: Object.keys(argTypes),
    template: `<value-stream-filters v-bind="$props" />`,
  });
};

const defaultArgs = {
  namespacePath: 'fake/namespace',
  groupPath: 'groups/fake/group',
  startDate: LAST_30_DAYS,
  endDate: getCurrentUtcDate(),
  predefinedDateRange: DATE_RANGE_LAST_30_DAYS_VALUE,
};

export const Default = {
  render: createStory(),
  args: defaultArgs,
};

export const CustomDateRange = {
  render: createStory(),
  args: {
    ...defaultArgs,
    predefinedDateRange: DATE_RANGE_CUSTOM_VALUE,
    startDate: nDaysBefore(getCurrentUtcDate(), 60, { utc: true }),
    endDate: nDaysBefore(getCurrentUtcDate(), 30, { utc: true }),
    minDate: DATE_RANGE_MIN_DATE,
  },
};

const projects = [
  { id: 'gid://gitlab/Project/1', name: 'GitLab', fullPath: 'gitlab-org/gitlab', avatarUrl: null },
  {
    id: 'gid://gitlab/Project/2',
    name: 'GitLab UI',
    fullPath: 'gitlab-org/gitlab-ui',
    avatarUrl: null,
  },
  {
    id: 'gid://gitlab/Project/3',
    name: 'Gitaly',
    fullPath: 'gitlab-org/gitaly',
    avatarUrl: null,
  },
];

const projectsApolloProvider = createMockApollo([
  [getProjects, () => ({ data: { group: { id: 'fake-groups', projects: { nodes: projects } } } })],
]);

export const WithSelectedProjects = {
  render: createStory(projectsApolloProvider),
  args: { ...defaultArgs, selectedProjects: projects.slice(0, 2) },
};

export const WithoutProjectFilter = {
  render: createStory(),
  args: { ...defaultArgs, hasProjectFilter: false },
};
