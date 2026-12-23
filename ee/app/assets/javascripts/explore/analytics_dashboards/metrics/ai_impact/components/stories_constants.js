/* eslint-disable @gitlab/require-i18n-strings */

// The table has 6 time periods, ordered from 5 months ago to the current month.
export const TIME_PERIOD_COUNT = 6;

// The "Change" column compares 1 month ago with 5 months ago (index 4 vs index 0), so these
// series make a metric trend up or down by a clearly visible amount.
const TREND_UP = [1, 1.15, 1.3, 1.5, 1.8, 1.4];
const TREND_DOWN = [1.8, 1.6, 1.4, 1.2, 1, 1.3];

const valueAt = (base, trend, index) => Math.round(base * trend[index] * 100) / 100;
const up = (base, index) => valueAt(base, TREND_UP, index);
const down = (base, index) => valueAt(base, TREND_DOWN, index);

const buildGroup = (fields) => ({
  data: { project: null, group: { __typename: 'Group', id: 'gid://gitlab/Group/1', ...fields } },
});

const flowMetric = ({ identifier, title, unit, value }) => ({
  __typename: 'ValueStreamAnalyticsMetric',
  identifier,
  title,
  unit,
  value,
  links: [],
});

export const buildDoraResponse = (index) =>
  buildGroup({
    dora: {
      __typename: 'GroupDora',
      metrics: [
        {
          __typename: 'DoraMetric',
          date: null,
          deployment_frequency: up(2, index),
          change_failure_rate: down(0.1, index),
          lead_time_for_changes: down(172800, index),
          time_to_restore_service: down(86400, index),
        },
      ],
    },
  });

export const buildFlowResponse = (index) =>
  buildGroup({
    flowMetrics: {
      __typename: 'GroupValueStreamAnalyticsFlowMetrics',
      cycle_time: flowMetric({
        identifier: 'cycle_time',
        title: 'Cycle time',
        unit: 'days',
        value: down(6, index),
      }),
      lead_time: flowMetric({
        identifier: 'lead_time',
        title: 'Lead time',
        unit: 'days',
        value: down(9, index),
      }),
      issues: flowMetric({
        identifier: 'issues',
        title: 'Issues created',
        unit: 'count',
        value: Math.round(up(120, index)),
      }),
      issues_completed: flowMetric({
        identifier: 'issues_completed',
        title: 'Issues completed',
        unit: 'count',
        value: Math.round(up(80, index)),
      }),
      deploys: flowMetric({
        identifier: 'deploys',
        title: 'Deploys',
        unit: 'count',
        value: Math.round(up(40, index)),
      }),
      median_time_to_merge: flowMetric({
        identifier: 'median_time_to_merge',
        title: 'Median time to merge',
        unit: 'days',
        value: down(1.5, index),
      }),
    },
  });

export const buildAiResponse = (index) =>
  buildGroup({
    aiMetrics: {
      __typename: 'AiMetrics',
      duoChatContributorsCount: Math.round(up(40, index)),
      duoUsedCount: Math.round(up(60, index)),
      rootCauseAnalysisUsersCount: Math.round(down(8, index)),
      codeReview: {
        __typename: 'codeReviewMetrics',
        requestReviewDuoCodeReviewOnMrByAuthorEventCount: Math.round(up(20, index)),
        requestReviewDuoCodeReviewOnMrByNonAuthorEventCount: Math.round(up(15, index)),
        postCommentDuoCodeReviewOnDiffEventCount: Math.round(up(90, index)),
        reactThumbsDownOnDuoCodeReviewCommentEventCount: 3,
        reactThumbsUpOnDuoCodeReviewCommentEventCount: 12,
      },
      codeSuggestions: {
        __typename: 'codeSuggestionMetrics',
        contributorsCount: Math.round(up(30, index)),
        shownCount: 1000,
        acceptedCount: Math.round(up(250, index)),
        languages: ['ruby', 'javascript'],
        ideNames: ['VS Code'],
        acceptedLinesOfCode: Math.round(up(900, index)),
        shownLinesOfCode: 3500,
      },
      agentPlatformChats: {
        __typename: 'agentPlatformMetrics',
        createdSessionEventCount: Math.round(up(300, index)),
      },
      agentPlatformFlows: {
        __typename: 'agentPlatformMetrics',
        createdSessionEventCount: Math.round(up(75, index)),
      },
    },
  });

export const buildMergeRequestsResponse = (index) =>
  buildGroup({
    mergeRequests: {
      __typename: 'MergeRequestConnection',
      merge_request_throughput: Math.round(up(150, index)),
    },
  });

export const buildMergeRequestsThroughputClickhouseResponse = (index) =>
  buildGroup({
    analytics: {
      __typename: 'Analytics',
      mergeRequests: {
        __typename: 'MergeRequestsAggregationScope',
        aggregated: {
          __typename: 'MergeRequestsAggregationResponseConnection',
          nodes: [
            {
              __typename: 'MergeRequestsAggregationResponse',
              throughputCount: Math.round(up(150, index)),
            },
          ],
        },
      },
    },
  });

export const buildVulnerabilitiesResponse = (index) =>
  buildGroup({
    vulnerabilitiesCountByDay: {
      __typename: 'VulnerabilitiesCountByDayConnection',
      nodes: [
        {
          __typename: 'VulnerabilitiesCountByDay',
          date: null,
          critical: Math.round(down(12, index)),
          high: Math.round(up(30, index)),
        },
      ],
    },
  });

export const buildContributorsResponse = (index) =>
  buildGroup({
    contributors: {
      __typename: 'ValueStreamDashboardCount',
      identifier: 'CONTRIBUTORS',
      count: Math.round(up(25, index)),
      recordedAt: '2026-01-11T19:11:05Z',
    },
  });

export const buildPipelineMetricsResponse = (index) => {
  const pipelineSuccessCount = Math.round(up(2600, index));
  const pipelineFailedCount = Math.round(down(600, index));
  const pipelineOtherCount = 300;

  return buildGroup({
    pipelineAnalytics: {
      __typename: 'PipelineAnalytics',
      aggregate: {
        __typename: 'PipelineAnalyticsPeriod',
        pipelineCount: pipelineSuccessCount + pipelineFailedCount + pipelineOtherCount,
        pipelineSuccessCount,
        pipelineFailedCount,
        pipelineOtherCount,
        durationStatistics: {
          __typename: 'CiDurationStatistics',
          pipelineDurationMedian: Math.round(down(540, index)),
        },
      },
    },
  });
};
