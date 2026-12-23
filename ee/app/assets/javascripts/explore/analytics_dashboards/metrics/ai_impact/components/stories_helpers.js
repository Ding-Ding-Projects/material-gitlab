import createMockApollo from 'helpers/mock_apollo_helper';
import DoraMetricsQuery from '~/analytics/shared/graphql/dora_metrics.query.graphql';
import FlowMetricsQuery from '~/analytics/shared/graphql/flow_metrics.query.graphql';
import AggregatedPipelineMetricsQuery from '~/explore/analytics_dashboards/metrics/graphql/get_aggregate_pipeline_metrics.query.graphql';
import MergeRequestsQuery from '~/explore/analytics_dashboards/metrics/graphql/merge_requests.query.graphql';
import AiMetricsQuery from 'ee/explore/analytics_dashboards/metrics/ai_impact/graphql/ai_metrics.query.graphql';
import ContributorCountQuery from 'ee/explore/analytics_dashboards/metrics/graphql/contributor_count.query.graphql';
import MergeRequestsThroughputClickhouseQuery from 'ee/explore/analytics_dashboards/metrics/graphql/merge_requests_throughput_clickhouse.query.graphql';
import VulnerabilitiesQuery from 'ee/explore/analytics_dashboards/metrics/graphql/vulnerabilities.query.graphql';
import {
  TIME_PERIOD_COUNT,
  buildAiResponse,
  buildContributorsResponse,
  buildDoraResponse,
  buildFlowResponse,
  buildMergeRequestsResponse,
  buildMergeRequestsThroughputClickhouseResponse,
  buildPipelineMetricsResponse,
  buildVulnerabilitiesResponse,
} from './stories_constants';

const QUERY_FIXTURES = [
  [DoraMetricsQuery, buildDoraResponse],
  [FlowMetricsQuery, buildFlowResponse],
  [AiMetricsQuery, buildAiResponse],
  [MergeRequestsQuery, buildMergeRequestsResponse],
  [MergeRequestsThroughputClickhouseQuery, buildMergeRequestsThroughputClickhouseResponse],
  [VulnerabilitiesQuery, buildVulnerabilitiesResponse],
  [ContributorCountQuery, buildContributorsResponse],
  [AggregatedPipelineMetricsQuery, buildPipelineMetricsResponse],
];

/**
 * Builds an Apollo provider that answers each MetricTable query with fixture data.
 *
 * The table sends one request per time period and query, oldest period first. Counting
 * the calls per query gives each period its own values, so the trend column isn't flat.
 *
 * @param {Function} [handler] - Overrides every query's handler, e.g. to stay loading or fail
 */
export const createMetricTableApolloProvider = (handler) =>
  createMockApollo(
    QUERY_FIXTURES.map(([query, buildResponse]) => {
      let callCount = 0;
      const resolveFixture = () => {
        const index = callCount % TIME_PERIOD_COUNT;
        callCount += 1;
        return Promise.resolve(buildResponse(index));
      };

      return [query, handler ?? resolveFixture];
    }),
  );
