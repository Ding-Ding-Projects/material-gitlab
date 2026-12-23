import PipelineStatusChart from './pipeline_status_chart.vue';
import { mockTimeSeries } from './stories_constants';

export default {
  component: PipelineStatusChart,
  title: 'ci/analytics/project_ci_cd_analytics/components/pipeline_status_chart',
};

export const Default = {
  args: { timeSeries: mockTimeSeries },
};

export const Loading = {
  args: { timeSeries: [], loading: true },
};

export const NoData = {
  args: { timeSeries: [] },
};
