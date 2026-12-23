import PipelinesStats from './pipelines_stats.vue';
import { mockAggregate } from './stories_constants';

export default {
  component: PipelinesStats,
  title: 'ci/analytics/project_ci_cd_analytics/components/pipelines_stats',
};

export const Default = {
  args: { aggregate: mockAggregate, failedPipelinesPath: '/pipelines?status=failed' },
};

export const Loading = {
  args: { loading: true },
};

export const NoData = {
  args: { aggregate: null },
};

export const NoFailures = {
  args: {
    aggregate: {
      ...mockAggregate,
      count: '640',
      failedCount: '0',
      durationStatistics: { p50: 95, p95: 210 },
    },
    failedPipelinesPath: '/pipelines?status=failed',
  },
};
