import setWindowLocation from 'helpers/set_window_location_helper';
import { TEST_HOST } from 'helpers/test_constants';
import {
  apiParams,
  apiParamsWithWildcardValues,
  filteredTokens,
  filteredTokensWithWildcardValues,
  groupedFilteredTokens,
  locationSearch,
  locationSearchWithWildcardValues,
  urlParams,
  urlParamsWithWildcardValues,
  savedViewFiltersObject,
  savedViewFilterTokens,
  saveSavedViewParams,
  saveSavedViewResponse,
  saveSavedViewWithSearchParams,
  saveSavedViewWithSearchResponse,
  editSavedViewParams,
  editSavedViewResponse,
  editSavedViewFormOnlyParams,
  editSavedViewFormOnlyResponse,
  savedViewFiltersWithWildcards,
  savedViewFilterTokensWithWildcards,
  savedViewFiltersWithIterationCadence,
  savedViewFilterTokensWithIterationCadence,
  savedViewFiltersWithIterationCadenceOnly,
  savedViewFilterTokensWithIterationCadenceOnly,
  savedViewFiltersWithMultipleIterationCadences,
  savedViewFilterTokensWithMultipleIterationCadences,
  savedViewFiltersWithNotParent,
  savedViewFilterTokensWithNotParent,
  savedViewFiltersWithSingleIn,
  savedViewFilterTokensWithSingleIn,
  savedViewFiltersWithHierarchyParent,
  savedViewFilterTokensWithHierarchyParent,
  savedViewFiltersWithHierarchyParentWildcard,
  savedViewFilterTokensWithHierarchyParentWildcard,
  savedViewFiltersWithMultipleSearchTokens,
  savedViewFilterTokensWithMultipleSearchTokens,
} from 'jest/work_items/list/mock_data';
import { createAlert } from '~/alert';
import { STATUS_CLOSED } from '~/issues/constants';
import { CREATED_DESC, UPDATED_DESC, urlSortParams } from '~/work_items/list/constants';
import getSubscribedSavedViewsQuery from '~/work_items/list/graphql/work_item_saved_views_namespace.query.graphql';
import {
  convertOldTypeTokenEnumToGid,
  convertToApiParams,
  convertToSearchQuery,
  convertToUrlParams,
  deriveSortKey,
  getFilterTokens,
  getInitialPageParams,
  getSortOptions,
  groupMultiSelectFilterTokens,
  getSavedViewFilterTokens,
  isCursorCompatibleWithApi,
  saveSavedView,
  handleEnforceSubscriptionLimit,
  updateCacheAfterSubscribe,
  updateCacheAfterViewRemoval,
  updateCacheAfterViewReorder,
  reorderSavedView,
  convertLegacyTypeFormat,
  mapWorkItemWidgetsToIssuableFields,
} from 'ee_else_ce/work_items/list/utils';
import {
  OPERATOR_IS,
  OPERATOR_NOT,
  TOKEN_TYPE_ASSIGNEE,
  TOKEN_TYPE_AUTHOR,
  TOKEN_TYPE_EPIC,
  TOKEN_TYPE_HEALTH,
  TOKEN_TYPE_ITERATION,
  TOKEN_TYPE_MILESTONE,
  TOKEN_TYPE_PARENT,
  TOKEN_TYPE_RELEASE,
  TOKEN_TYPE_TYPE,
  TOKEN_TYPE_WEIGHT,
} from '~/vue_shared/components/filtered_search_bar/constants';
import { DEFAULT_PAGE_SIZE } from '~/issuable/list/constants';

jest.mock('~/alert');

describe('convertOldTypeTokenEnumToGid', () => {
  const workItemTypesConfiguration = [
    { id: 'gid://gitlab/WorkItems::Type/1', name: 'Issue' },
    { id: 'gid://gitlab/WorkItems::Type/2', name: 'Incident' },
    { id: 'gid://gitlab/WorkItems::Type/3', name: 'Test Case' },
    { id: 'gid://gitlab/WorkItems::Type/4', name: 'Requirement' },
    { id: 'gid://gitlab/WorkItems::Type/5', name: 'Task' },
    { id: 'gid://gitlab/WorkItems::Type/6', name: 'Objective' },
    { id: 'gid://gitlab/WorkItems::Type/7', name: 'Key Result' },
    { id: 'gid://gitlab/WorkItems::Type/8', name: 'Epic' },
    { id: 'gid://gitlab/WorkItems::Type/9', name: 'Ticket' },
  ];

  it('converts lowercase epic to 6, and shows alert telling user to update their bookmarks', () => {
    const tokens = [
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: 'epic' } },
    ];
    expect(convertOldTypeTokenEnumToGid(tokens, workItemTypesConfiguration)).toEqual([
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: '8' } },
    ]);
    expect(createAlert).toHaveBeenCalledWith({
      message:
        'The Type filter URL has been changed. Please update any bookmarks or links that reference the old URL.',
      variant: 'info',
    });
  });

  it('converts screaming snake case KEY_RESULT to 7', () => {
    const tokens = [
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: 'KEY_RESULT' } },
    ];
    expect(convertOldTypeTokenEnumToGid(tokens, workItemTypesConfiguration)).toEqual([
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: '7' } },
    ]);
  });

  it('converts multiSelect values', () => {
    const tokens = [
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '!=', data: ['ISSUE', 'INCIDENT'] } },
    ];
    expect(convertOldTypeTokenEnumToGid(tokens, workItemTypesConfiguration)).toEqual([
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '!=', data: ['1', '2'] } },
    ]);
  });

  describe('when the type token contains an unknown enum value', () => {
    let tokens;

    beforeEach(() => {
      tokens = [
        { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
        { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: 'NON_EXISTENT_TYPE' } },
      ];
    });

    it('removes type token', () => {
      expect(convertOldTypeTokenEnumToGid(tokens, workItemTypesConfiguration)).toEqual([
        { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      ]);
    });
  });

  it('leaves a numeric type token unchanged without an alert', () => {
    const tokens = [
      { type: TOKEN_TYPE_AUTHOR, value: { operator: '=', data: 'root' } },
      { type: TOKEN_TYPE_TYPE, value: { operator: '=', data: '8' } },
    ];
    expect(convertOldTypeTokenEnumToGid(tokens, workItemTypesConfiguration)).toEqual(tokens);
    expect(createAlert).not.toHaveBeenCalled();
  });
});

describe('getInitialPageParams', () => {
  it('returns page params with the default page size without arguments', () => {
    expect(getInitialPageParams()).toEqual({ firstPageSize: DEFAULT_PAGE_SIZE });
  });

  it('returns page params with the given page size', () => {
    const pageSize = 100;
    expect(getInitialPageParams(pageSize)).toEqual({ firstPageSize: pageSize });
  });

  it('normalizes null cursors to undefined', () => {
    const pageParams = getInitialPageParams(100, undefined, undefined, null, null);

    expect(pageParams.afterCursor).toBeUndefined();
    expect(pageParams.beforeCursor).toBeUndefined();
  });

  describe('when lastPageSize is provided', () => {
    let lastPageSize;
    let beforeCursor;
    let pageParams;

    beforeEach(() => {
      const firstPageSize = 100;
      lastPageSize = 50;
      const afterCursor = undefined;
      beforeCursor = 'randomCursorString';
      pageParams = getInitialPageParams(
        100,
        firstPageSize,
        lastPageSize,
        afterCursor,
        beforeCursor,
      );
    });

    it('does not return firstPageSize', () => {
      expect(pageParams).toEqual({ lastPageSize, beforeCursor });
    });
  });
});

describe('isCursorCompatibleWithApi', () => {
  const graphqlCursor = btoa(
    JSON.stringify({ created_at: '2025-12-14 17:09:52.000000000 +0000', id: '203' }),
  );

  const restCursor = btoa(
    JSON.stringify({
      created_at: '2025-12-14 17:09:52.000000000 +0000',
      id: '203',
      _kd: 'n',
    }),
  );

  const restOffsetCursor = btoa(JSON.stringify({ offset: 20 }));

  it.each([null, undefined, ''])('accepts the empty cursor %p in either API mode', (cursor) => {
    expect(isCursorCompatibleWithApi(cursor, true)).toBe(true);
    expect(isCursorCompatibleWithApi(cursor, false)).toBe(true);
  });

  it('accepts a REST cursor in REST API mode', () => {
    expect(isCursorCompatibleWithApi(restCursor, true)).toBe(true);
  });

  it('accepts a REST offset cursor in REST API mode', () => {
    expect(isCursorCompatibleWithApi(restOffsetCursor, true)).toBe(true);
  });

  it('rejects a REST offset cursor in GraphQL API mode', () => {
    expect(isCursorCompatibleWithApi(restOffsetCursor, false)).toBe(false);
  });

  it('rejects a GraphQL cursor in REST API mode', () => {
    expect(isCursorCompatibleWithApi(graphqlCursor, true)).toBe(false);
  });

  it('accepts a GraphQL cursor in GraphQL API mode', () => {
    expect(isCursorCompatibleWithApi(graphqlCursor, false)).toBe(true);
  });

  it('rejects a REST cursor in GraphQL API mode', () => {
    expect(isCursorCompatibleWithApi(restCursor, false)).toBe(false);
  });

  it.each(['1', '2', '12'])('returns false for page number %p in either API mode', (cursor) => {
    expect(isCursorCompatibleWithApi(cursor, true)).toBe(false);
    expect(isCursorCompatibleWithApi(cursor, false)).toBe(false);
  });

  it('passes through an invalid base64 cursor in either API mode', () => {
    expect(isCursorCompatibleWithApi('not-a-valid-cursor!!!', true)).toBe(true);
    expect(isCursorCompatibleWithApi('not-a-valid-cursor!!!', false)).toBe(true);
  });

  describe('when the decoded cursor is not a JSON object', () => {
    const graphqlOffsetCursor = btoa('20');
    const stringCursor = btoa('"just a string"');

    it('returns true with GraphQL API mode, which issues bare integer offset cursors', () => {
      expect(isCursorCompatibleWithApi(graphqlOffsetCursor, false)).toBe(true);
      expect(isCursorCompatibleWithApi(stringCursor, false)).toBe(true);
    });

    it('returns false with REST API mode, which rejects such cursors', () => {
      expect(isCursorCompatibleWithApi(graphqlOffsetCursor, true)).toBe(false);
      expect(isCursorCompatibleWithApi(stringCursor, true)).toBe(false);
    });
  });
});

describe('deriveSortKey', () => {
  describe('when given a legacy sort', () => {
    it.each(Object.keys(urlSortParams))('returns the equivalent GraphQL sort enum', (sort) => {
      const legacySort = urlSortParams[sort];
      expect(deriveSortKey({ sort: legacySort })).toBe(sort);
    });
  });

  describe('when given a GraphQL sort enum', () => {
    it.each(Object.keys(urlSortParams))('returns a GraphQL sort enum', (sort) => {
      expect(deriveSortKey({ sort })).toBe(sort);
    });
  });

  describe('when given neither a legacy sort nor a GraphQL sort enum', () => {
    it.each(['', 'asdf', null, undefined])('returns CREATED_DESC by default', (sort) => {
      expect(deriveSortKey({ sort })).toBe(CREATED_DESC);
    });

    it.each(['', 'asdf', null, undefined])(
      'defaults to UPDATED_DESC for closed work items',
      (sort) => {
        expect(deriveSortKey({ sort, state: STATUS_CLOSED })).toBe(UPDATED_DESC);
      },
    );
  });
});

describe('getSortOptions', () => {
  describe.each`
    hasIssuableHealthStatusFeature | hasIssueWeightsFeature | hasBlockedIssuesFeature | length | containsHealthStatus | containsWeight | containsBlocking
    ${false}                       | ${false}               | ${false}                | ${10}  | ${false}             | ${false}       | ${false}
    ${false}                       | ${false}               | ${true}                 | ${11}  | ${false}             | ${false}       | ${true}
    ${false}                       | ${true}                | ${false}                | ${11}  | ${false}             | ${true}        | ${false}
    ${false}                       | ${true}                | ${true}                 | ${12}  | ${false}             | ${true}        | ${true}
    ${true}                        | ${false}               | ${false}                | ${11}  | ${true}              | ${false}       | ${false}
    ${true}                        | ${false}               | ${true}                 | ${12}  | ${true}              | ${false}       | ${true}
    ${true}                        | ${true}                | ${false}                | ${12}  | ${true}              | ${true}        | ${false}
    ${true}                        | ${true}                | ${true}                 | ${13}  | ${true}              | ${true}        | ${true}
  `(
    'when hasIssuableHealthStatusFeature=$hasIssuableHealthStatusFeature, hasIssueWeightsFeature=$hasIssueWeightsFeature and hasBlockedIssuesFeature=$hasBlockedIssuesFeature',
    ({
      hasIssuableHealthStatusFeature,
      hasIssueWeightsFeature,
      hasBlockedIssuesFeature,
      length,
      containsHealthStatus,
      containsWeight,
      containsBlocking,
    }) => {
      const sortOptions = getSortOptions({
        hasBlockedIssuesFeature,
        hasIssuableHealthStatusFeature,
        hasIssueWeightsFeature,
      });

      it('returns the correct length of sort options', () => {
        expect(sortOptions).toHaveLength(length);
      });

      it(`${containsHealthStatus ? 'contains' : 'does not contain'} health status option`, () => {
        expect(sortOptions.some((option) => option.title === 'Health')).toBe(containsHealthStatus);
      });

      it(`${containsWeight ? 'contains' : 'does not contain'} weight option`, () => {
        expect(sortOptions.some((option) => option.title === 'Weight')).toBe(containsWeight);
      });

      it(`${containsBlocking ? 'contains' : 'does not contain'} blocking option`, () => {
        expect(sortOptions.some((option) => option.title === 'Blocking')).toBe(containsBlocking);
      });
    },
  );
});

describe('getFilterTokens', () => {
  it('returns filtered tokens given "window.location.search"', () => {
    expect(getFilterTokens(locationSearch)).toEqual(filteredTokens);
  });

  it('returns filtered tokens given "window.location.search" with wildcard values', () => {
    expect(getFilterTokens(locationSearchWithWildcardValues)).toEqual(
      filteredTokensWithWildcardValues,
    );
  });
});

describe('convertToApiParams', () => {
  beforeEach(() => {
    setWindowLocation(TEST_HOST);
  });

  it('returns api params given filtered tokens', () => {
    expect(convertToApiParams(filteredTokens)).toEqual(apiParams);
  });

  it('returns api params given filtered tokens with wildcard values', () => {
    expect(convertToApiParams(filteredTokensWithWildcardValues)).toEqual(
      apiParamsWithWildcardValues,
    );
  });

  it('splits an iteration cadence token into a cadence and a wildcard param', () => {
    expect(convertToApiParams(savedViewFilterTokensWithIterationCadence)).toEqual({
      iterationCadenceId: 'gid://gitlab/Iterations::Cadence/5',
      iterationWildcardId: 'CURRENT',
    });
  });

  describe('"Me" wildcard value', () => {
    it('maps a "Me" assignee to the assignee wildcard param', () => {
      const tokens = [{ type: TOKEN_TYPE_ASSIGNEE, value: { data: 'Me', operator: OPERATOR_IS } }];

      expect(convertToApiParams(tokens)).toEqual({ assigneeWildcardId: 'ME' });
    });

    // "Me" is a wildcard only for user-valued tokens (currently just assignee).
    // A milestone literally named "Me" must still filter by title.
    it('treats a "Me" milestone as a title, not a wildcard', () => {
      const tokens = [{ type: TOKEN_TYPE_MILESTONE, value: { data: 'Me', operator: OPERATOR_IS } }];

      expect(convertToApiParams(tokens)).toEqual({ milestoneTitle: 'Me' });
    });

    // Every other wildcard token must keep "Me" as a literal value rather than
    // routing it to an uppercased `<x>WildcardId` enum param.
    it.each([
      TOKEN_TYPE_RELEASE,
      TOKEN_TYPE_ITERATION,
      TOKEN_TYPE_EPIC,
      TOKEN_TYPE_WEIGHT,
      TOKEN_TYPE_HEALTH,
      TOKEN_TYPE_PARENT,
    ])('does not route a "Me" %s value to a wildcard param', (type) => {
      const params = convertToApiParams([{ type, value: { data: 'Me', operator: OPERATOR_IS } }]);

      expect(JSON.stringify(params)).not.toContain('"ME"');
    });
  });
});

describe('convertToUrlParams', () => {
  beforeEach(() => {
    setWindowLocation(TEST_HOST);
  });

  it('returns url params given filtered tokens', () => {
    expect(convertToUrlParams(filteredTokens)).toEqual(urlParams);
  });

  it('returns url params given filtered tokens with wildcard values', () => {
    setWindowLocation('?assignee_id=123');

    expect(convertToUrlParams(filteredTokensWithWildcardValues)).toEqual(
      urlParamsWithWildcardValues,
    );
  });
});

describe('convertToSearchQuery', () => {
  it('returns search string given filtered tokens', () => {
    expect(convertToSearchQuery(filteredTokens)).toBe('find issues');
  });
});

describe('groupMultiSelectFilterTokens', () => {
  it('groups multiSelect filter tokens with || and != operators', () => {
    expect(
      groupMultiSelectFilterTokens(filteredTokens, [
        { type: 'assignee', multiSelect: true },
        { type: 'author', multiSelect: true },
        { type: 'label', multiSelect: true },
      ]),
    ).toEqual(groupedFilteredTokens);
  });

  it('flattens tokens that already carry array data instead of nesting them', () => {
    expect(
      groupMultiSelectFilterTokens(
        [
          { type: 'assignee', value: { data: ['patty', 'selma'], operator: '!=' } },
          { type: 'assignee', value: { data: 'selma', operator: '!=' } },
          { type: 'assignee', value: { data: ['carl'], operator: '!=' } },
        ],
        [{ type: 'assignee', multiSelect: true }],
      ),
    ).toEqual([{ type: 'assignee', value: { data: ['patty', 'selma', 'carl'], operator: '!=' } }]);
  });
});

describe('getSavedViewFilterTokens', () => {
  it('returns valid filter tokens given a saved view filters object', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersObject)).toEqual(savedViewFilterTokens);
  });

  it('capitalizes wildcard filter values', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithWildcards)).toEqual(
      savedViewFilterTokensWithWildcards,
    );
  });

  it('handles not[parentIds] filter', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithNotParent)).toEqual(
      savedViewFilterTokensWithNotParent,
    );
  });

  it('handles single value in filter', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithSingleIn)).toEqual(
      savedViewFilterTokensWithSingleIn,
    );
  });

  it('handles hierarchyFilters with parentIds', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithHierarchyParent)).toEqual(
      savedViewFilterTokensWithHierarchyParent,
    );
  });

  it('handles hierarchyFilters with parentWildcardId', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithHierarchyParentWildcard)).toEqual(
      savedViewFilterTokensWithHierarchyParentWildcard,
    );
  });

  it('splits saved view search string into multiple tokens', () => {
    expect(getSavedViewFilterTokens(savedViewFiltersWithMultipleSearchTokens)).toEqual(
      savedViewFilterTokensWithMultipleSearchTokens,
    );
  });

  describe('not filters', () => {
    // The server resolves ids back to names, so it returns an array even for one value. The
    // filter bar emits a plain string for these tokens, so they have to be unwrapped here.
    it.each`
      apiParamKey         | tokenType               | value
      ${'milestoneTitle'} | ${TOKEN_TYPE_MILESTONE} | ${'v1.0'}
      ${'releaseTag'}     | ${TOKEN_TYPE_RELEASE}   | ${'v1.0'}
      ${'iterationId'}    | ${TOKEN_TYPE_ITERATION} | ${'1'}
    `('unwraps a single-valued not[$apiParamKey]', ({ apiParamKey, tokenType, value }) => {
      expect(getSavedViewFilterTokens({ not: { [apiParamKey]: [value] } })).toEqual([
        { type: tokenType, value: { data: value, operator: OPERATOR_NOT } },
      ]);
    });

    it('returns one token per value for a single-select filter', () => {
      expect(getSavedViewFilterTokens({ not: { milestoneTitle: ['v1.0', 'v2.0'] } })).toEqual([
        { type: TOKEN_TYPE_MILESTONE, value: { data: 'v1.0', operator: OPERATOR_NOT } },
        { type: TOKEN_TYPE_MILESTONE, value: { data: 'v2.0', operator: OPERATOR_NOT } },
      ]);
    });

    it('regroups a multi-select filter into one token', () => {
      const tokens = getSavedViewFilterTokens({ not: { labelName: ['Blue', 'Rose'] } });

      expect(groupMultiSelectFilterTokens(tokens, [{ type: 'label', multiSelect: true }])).toEqual([
        { type: 'label', value: { data: ['Blue', 'Rose'], operator: OPERATOR_NOT } },
      ]);
    });
  });

  describe('date filters', () => {
    it.each([
      ['closedBefore', 'closed', '<'],
      ['createdAfter', 'created', '≥'],
      ['dueBefore', 'due-date', '<'],
      ['updatedAfter', 'updated', '≥'],
    ])('strips the time component from %s', (apiParamKey, tokenType, operator) => {
      expect(getSavedViewFilterTokens({ [apiParamKey]: '2025-06-15T23:30:00.000+09:00' })).toEqual([
        { type: tokenType, value: { data: '2025-06-15', operator } },
      ]);
    });

    it('leaves a plain YYYY-MM-DD value unchanged', () => {
      expect(getSavedViewFilterTokens({ createdAfter: '2025-06-15' })).toEqual([
        { type: 'created', value: { data: '2025-06-15', operator: '≥' } },
      ]);
    });
  });

  describe('iteration cadence', () => {
    it('combines the iteration wildcard and cadence into a single token', () => {
      expect(getSavedViewFilterTokens(savedViewFiltersWithIterationCadence)).toEqual(
        savedViewFilterTokensWithIterationCadence,
      );
    });

    // The cadence key comes first in the params `convertToApiParams` builds,
    // so the wildcard must be found regardless of which key is visited first.
    it('combines the iteration wildcard and cadence whichever key comes first', () => {
      const { iterationWildcardId, iterationCadenceId } = savedViewFiltersWithIterationCadence;

      expect(getSavedViewFilterTokens({ iterationCadenceId, iterationWildcardId })).toEqual(
        savedViewFilterTokensWithIterationCadence,
      );
    });

    it('defaults the wildcard to Any for a cadence saved without a wildcard', () => {
      expect(getSavedViewFilterTokens(savedViewFiltersWithIterationCadenceOnly)).toEqual(
        savedViewFilterTokensWithIterationCadenceOnly,
      );
    });

    it('returns a token for each saved cadence', () => {
      expect(getSavedViewFilterTokens(savedViewFiltersWithMultipleIterationCadences)).toEqual(
        savedViewFilterTokensWithMultipleIterationCadences,
      );
    });

    it('leaves an iteration wildcard saved without a cadence alone', () => {
      expect(getSavedViewFilterTokens({ iterationWildcardId: 'CURRENT' })).toEqual([
        { type: TOKEN_TYPE_ITERATION, value: { data: 'Current', operator: OPERATOR_IS } },
      ]);
    });

    it('leaves a plain iteration id alone', () => {
      expect(getSavedViewFilterTokens({ iterationId: ['1'] })).toEqual([
        { type: TOKEN_TYPE_ITERATION, value: { data: '1', operator: OPERATOR_IS } },
      ]);
    });

    it('ignores an empty cadence list', () => {
      expect(
        getSavedViewFilterTokens({ iterationWildcardId: 'CURRENT', iterationCadenceId: [] }),
      ).toEqual([
        { type: TOKEN_TYPE_ITERATION, value: { data: 'Current', operator: OPERATOR_IS } },
      ]);
    });

    // Regression: the cadence used to come back as a bare GID, which
    // convertToApiParams then sent as `iterationId` instead of `iterationCadenceId`.
    it('round trips through the api params', () => {
      const tokens = savedViewFilterTokensWithIterationCadence;

      expect(getSavedViewFilterTokens(convertToApiParams(tokens))).toEqual(tokens);
    });
  });
});

describe('convertLegacyTypeFormat', () => {
  const getWorkItemTypeConfiguration = jest
    .fn()
    .mockReturnValue({ id: 'gid://gitlab/WorkItems::Type/1' });
  const createTokens = (data) => [{ type: 'type', value: { data } }];

  it.each`
    data                                | expected
    ${'issue'}                          | ${'1'}
    ${'KEY_RESULT'}                     | ${'1'}
    ${['task']}                         | ${['1']}
    ${['issue', 'task']}                | ${['1', '1']}
    ${'gid://gitlab/WorkItems::Type/5'} | ${'5'}
  `('converts enums and gids to a number', ({ data, expected }) => {
    const tokens = createTokens(data);
    const expectedTokens = createTokens(expected);
    expect(convertLegacyTypeFormat(tokens, getWorkItemTypeConfiguration)).toEqual(expectedTokens);
  });

  describe('when there are multiple type tokens', () => {
    let tokens;

    beforeEach(() => {
      tokens = [
        { type: 'type', value: { data: 'gid://gitlab/WorkItems::Type/1001' } },
        { type: 'type', value: { data: 'gid://gitlab/WorkItems::Type/1002' } },
      ];
    });

    it('converts each type token', () => {
      const expectedTokens = [
        { type: 'type', value: { data: '1001' } },
        { type: 'type', value: { data: '1002' } },
      ];
      expect(convertLegacyTypeFormat(tokens, getWorkItemTypeConfiguration)).toEqual(expectedTokens);
    });
  });
});

describe('handleEnforceSubscriptionLimit', () => {
  let mockApolloClient;
  let mockQuery;
  let mockMutate;

  beforeEach(() => {
    mockQuery = jest.fn();
    mockMutate = jest.fn();
    mockApolloClient = {
      query: mockQuery,
      mutate: mockMutate,
    };
  });

  describe('when the saved view subscriptions are under the limit', () => {
    beforeEach(() => {
      mockQuery.mockResolvedValue({
        data: {
          namespace: {
            savedViews: {
              nodes: [
                { id: 'gid://gitlab/SavedView/1', name: 'View 1' },
                { id: 'gid://gitlab/SavedView/2', name: 'View 2' },
              ],
            },
          },
        },
      });
    });

    it('does not unsubscribe', async () => {
      await handleEnforceSubscriptionLimit({
        subscribedSavedViewLimit: 5,
        apolloClient: mockApolloClient,
        namespacePath: 'my-group',
      });

      expect(mockQuery).toHaveBeenCalledWith({
        query: expect.anything(),
        variables: {
          fullPath: 'my-group',
          subscribedOnly: true,
          sort: 'RELATIVE_POSITION',
        },
        fetchPolicy: 'cache-only',
      });
      expect(mockMutate).not.toHaveBeenCalled();
    });
  });

  it('unsubscribes from the second-to-last view if creating a view exceeds the subscription limit', async () => {
    mockQuery.mockResolvedValue({
      data: {
        namespace: {
          savedViews: {
            nodes: [
              { id: 'gid://gitlab/SavedView/1', name: 'View 1' },
              { id: 'gid://gitlab/SavedView/2', name: 'View 2' },
              { id: 'gid://gitlab/SavedView/3', name: 'View 3' },
              { id: 'gid://gitlab/SavedView/4', name: 'View 4' },
            ],
          },
        },
      },
    });
    mockMutate.mockResolvedValue({});

    await handleEnforceSubscriptionLimit({
      subscribedSavedViewLimit: 3,
      apolloClient: mockApolloClient,
      namespacePath: 'my-group',
      creating: true,
    });

    expect(mockMutate).toHaveBeenCalledWith(
      expect.objectContaining({
        variables: {
          input: {
            id: 'gid://gitlab/SavedView/3', // Second-to-last view
          },
        },
      }),
    );
  });

  describe('when the saved view subscriptions exceed the limit without creating a view', () => {
    beforeEach(() => {
      mockQuery.mockResolvedValue({
        data: {
          namespace: {
            savedViews: {
              nodes: [
                { id: 'gid://gitlab/SavedView/1', name: 'View 1' },
                { id: 'gid://gitlab/SavedView/2', name: 'View 2' },
                { id: 'gid://gitlab/SavedView/3', name: 'View 3' },
                { id: 'gid://gitlab/SavedView/4', name: 'View 4' },
              ],
            },
          },
        },
      });
      mockMutate.mockResolvedValue({});
    });

    it('unsubscribes from second-to-last view', async () => {
      await handleEnforceSubscriptionLimit({
        subscribedSavedViewLimit: 3,
        apolloClient: mockApolloClient,
        namespacePath: 'my-group',
        creating: false,
      });

      expect(mockMutate).toHaveBeenCalledWith(
        expect.objectContaining({
          variables: {
            input: {
              id: 'gid://gitlab/SavedView/4',
            },
          },
        }),
      );
    });
  });
});

describe('saveSavedView', () => {
  let mockApolloClient;
  let mockMutate;
  let mockQuery;

  beforeEach(() => {
    mockMutate = jest.fn();
    mockQuery = jest.fn();
    mockApolloClient = {
      mutate: mockMutate,
      query: mockQuery,
    };
  });

  describe('when creating a new saved view', () => {
    it('calls mutate with workItemSavedViewCreate', async () => {
      const params = {
        ...saveSavedViewParams,
        apolloClient: mockApolloClient,
        subscribedSavedViewLimit: 5,
      };

      mockMutate.mockResolvedValue(saveSavedViewResponse);

      mockQuery.mockResolvedValue({
        data: {
          namespace: {
            savedViews: {
              nodes: [{ id: 'gid://gitlab/SavedView/1', name: 'View 1' }],
            },
          },
        },
      });

      const result = await saveSavedView(params);

      expect(mockMutate).toHaveBeenCalledWith(
        expect.objectContaining({
          variables: {
            input: {
              namespacePath: 'my-group',
              name: 'My View',
              description: 'A test view',
              isPrivate: false,
              filters: { state: 'opened' },
              sort: 'CREATED_DESC',
              displaySettings: { groupBy: 'assignee' },
            },
          },
        }),
      );
      expect(result.data.workItemSavedViewCreate.savedView.id).toBe('gid://gitlab/SavedView/1');
    });

    it('joins search filters before calling mutate', async () => {
      const params = {
        ...saveSavedViewWithSearchParams,
        apolloClient: mockApolloClient,
        subscribedSavedViewLimit: 5,
      };

      mockMutate.mockResolvedValue(saveSavedViewWithSearchResponse);

      mockQuery.mockResolvedValue({
        data: {
          namespace: {
            savedViews: {
              nodes: [{ id: 'gid://gitlab/SavedView/1', name: 'View 1' }],
            },
          },
        },
      });

      await saveSavedView(params);

      expect(mockMutate).toHaveBeenCalledWith(
        expect.objectContaining({
          variables: {
            input: {
              namespacePath: 'my-group',
              name: 'My View',
              description: 'A test view',
              isPrivate: false,
              filters: { in: 'TITLE', search: 'work__SV__items' },
              sort: 'CREATED_DESC',
              displaySettings: { groupBy: 'assignee' },
            },
          },
        }),
      );
    });

    describe('when enforceSubscriptionLimit is true', () => {
      let params;

      beforeEach(() => {
        mockQuery = jest.fn().mockResolvedValue({
          data: {
            namespace: {
              savedViews: {
                nodes: [{ id: 'gid://gitlab/SavedView/1', name: 'View 1' }],
              },
            },
          },
        });

        const apolloClient = {
          mutate: mockMutate,
          query: mockQuery,
        };

        params = {
          ...saveSavedViewParams,
          apolloClient,
          enforceSubscriptionLimit: true,
          subscribedSavedViewLimit: 3,
        };

        mockMutate.mockResolvedValue(saveSavedViewResponse);
      });

      it('calls handleEnforceSubscriptionLimit', async () => {
        await saveSavedView(params);

        expect(mockQuery).toHaveBeenCalledWith({
          query: expect.anything(),
          variables: {
            fullPath: 'my-group',
            subscribedOnly: true,
            sort: 'RELATIVE_POSITION',
          },
          fetchPolicy: 'cache-only',
        });
      });
    });

    describe('when enforceSubscriptionLimit is false', () => {
      let params;

      beforeEach(() => {
        const apolloClient = {
          mutate: mockMutate,
          query: mockQuery,
        };

        params = {
          ...saveSavedViewParams,
          apolloClient,
          enforceSubscriptionLimit: false,
          subscribedSavedViewLimit: 3,
        };

        mockMutate.mockResolvedValue(saveSavedViewResponse);
      });

      it('does not call handleEnforceSubscriptionLimit', async () => {
        await saveSavedView(params);

        expect(mockQuery).not.toHaveBeenCalled();
      });
    });

    describe('when the create saved view mutation returns errors', () => {
      let errorResponse;
      let params;

      beforeEach(() => {
        errorResponse = {
          data: {
            workItemSavedViewCreate: {
              savedView: null,
              errors: ['You do not have permission to create this saved view.'],
            },
          },
        };

        mockMutate.mockResolvedValue(errorResponse);

        mockQuery.mockResolvedValue({
          data: {
            namespace: {
              savedViews: {
                nodes: [],
              },
            },
          },
        });

        params = {
          ...saveSavedViewParams,
          apolloClient: mockApolloClient,
          subscribedSavedViewLimit: 5,
        };
      });

      it('does not update cache', async () => {
        await saveSavedView(params);

        const { update } = mockMutate.mock.calls[0][0];
        const mockCache = { readQuery: jest.fn(), writeQuery: jest.fn() };
        update(mockCache, { data: errorResponse.data });

        expect(mockCache.readQuery).not.toHaveBeenCalled();
        expect(mockCache.writeQuery).not.toHaveBeenCalled();
      });
    });
  });

  describe('when editing a saved view', () => {
    it('calls mutate with workItemSavedViewUpdate', async () => {
      const params = {
        ...editSavedViewParams,
        apolloClient: mockApolloClient,
        subscribedSavedViewLimit: 5,
      };

      mockMutate.mockResolvedValue(editSavedViewResponse);

      const result = await saveSavedView(params);

      expect(mockMutate).toHaveBeenCalledWith(
        expect.objectContaining({
          variables: {
            input: {
              id: 'gid://gitlab/SavedView/1',
              name: 'Updated View',
              description: 'Updated description',
              isPrivate: false,
              filters: { state: 'closed' },
              sort: 'UPDATED_DESC',
              displaySettings: { groupBy: 'status' },
            },
          },
        }),
      );
      expect(result.data.workItemSavedViewUpdate.savedView.name).toBe('Updated View');
    });

    it('does not enforce the subscription limit on a saved view edit', async () => {
      const apolloClient = {
        mutate: mockMutate,
        query: mockQuery,
      };

      const params = {
        ...editSavedViewParams,
        apolloClient,
        subscribedSavedViewLimit: 3,
      };

      mockMutate.mockResolvedValue(editSavedViewResponse);

      await saveSavedView(params);

      expect(mockQuery).not.toHaveBeenCalled();
    });

    describe('when editing only the saved view form', () => {
      let params;

      beforeEach(() => {
        params = {
          ...editSavedViewFormOnlyParams,
          apolloClient: mockApolloClient,
          subscribedSavedViewLimit: 5,
        };

        mockMutate.mockResolvedValue(editSavedViewFormOnlyResponse);
      });

      it('excludes filters and sort', async () => {
        await saveSavedView(params);

        const callArgs = mockMutate.mock.calls[0][0];
        expect(callArgs.variables.input).toEqual({
          id: 'gid://gitlab/SavedView/1',
          name: 'Updated View',
          description: 'Updated description',
          isPrivate: false,
        });
        expect(callArgs.variables.input.filters).toBeUndefined();
        expect(callArgs.variables.input.sort).toBeUndefined();
        expect(callArgs.variables.input.displaySettings).toBeUndefined();
      });
    });

    describe('when the update saved view mutation returns errors', () => {
      let errorResponse;
      let params;

      beforeEach(() => {
        errorResponse = {
          data: {
            workItemSavedViewUpdate: {
              savedView: null,
              errors: ['Only the author can change visibility settings'],
            },
          },
        };

        mockMutate.mockResolvedValue(errorResponse);

        params = {
          ...editSavedViewParams,
          apolloClient: mockApolloClient,
          subscribedSavedViewLimit: 5,
        };
      });

      it('does not update cache', async () => {
        await saveSavedView(params);

        const { update } = mockMutate.mock.calls[0][0];
        const mockCache = { readQuery: jest.fn(), writeQuery: jest.fn() };
        update(mockCache, { data: errorResponse.data });

        expect(mockCache.readQuery).not.toHaveBeenCalled();
        expect(mockCache.writeQuery).not.toHaveBeenCalled();
      });
    });
  });

  describe('alphabetical cache ordering (subscribedOnly: false)', () => {
    const buildCacheData = (views) => ({
      namespace: {
        savedViews: {
          nodes: views.map((v) => ({ ...v })),
        },
      },
    });
    const buildSubscribedAwareCache = (existingViews) => ({
      readQuery: jest
        .fn()
        .mockImplementation(({ variables }) =>
          variables.subscribedOnly ? null : buildCacheData(existingViews),
        ),
      writeQuery: jest.fn(),
    });

    const existingViews = [
      { id: 'gid://gitlab/SavedView/1', name: 'Alpha View' },
      { id: 'gid://gitlab/SavedView/2', name: 'Beta View' },
      { id: 'gid://gitlab/SavedView/3', name: 'Gamma View' },
    ];

    it.each`
      description                                        | newView                                                      | savedViewFixture       | mutationKey                  | expectedOrder
      ${'inserts a new view in alphabetical position'}   | ${{ id: 'gid://gitlab/SavedView/4', name: 'Beta-ish View' }} | ${saveSavedViewParams} | ${'workItemSavedViewCreate'} | ${['Alpha View', 'Beta View', 'Beta-ish View', 'Gamma View']}
      ${'appends a view at end when name sorts last'}    | ${{ id: 'gid://gitlab/SavedView/4', name: 'Zeta View' }}     | ${saveSavedViewParams} | ${'workItemSavedViewCreate'} | ${['Alpha View', 'Beta View', 'Gamma View', 'Zeta View']}
      ${'re-inserts a renamed view in correct position'} | ${{ id: 'gid://gitlab/SavedView/1', name: 'Zeta View' }}     | ${editSavedViewParams} | ${'workItemSavedViewUpdate'} | ${['Beta View', 'Gamma View', 'Zeta View']}
    `('$description', async ({ newView, savedViewFixture, mutationKey, expectedOrder }) => {
      const mockCache = buildSubscribedAwareCache(existingViews);
      const mutationData = { [mutationKey]: { savedView: newView, errors: [] } };

      mockMutate.mockResolvedValue({ data: mutationData });
      mockQuery.mockResolvedValue({ data: { namespace: { savedViews: { nodes: [] } } } });

      await saveSavedView({
        ...savedViewFixture,
        apolloClient: mockApolloClient,
        subscribedSavedViewLimit: 5,
      });

      const { update } = mockMutate.mock.calls[0][0];
      update(mockCache, { data: mutationData });

      expect(mockCache.writeQuery).toHaveBeenCalledWith(
        expect.objectContaining({
          query: getSubscribedSavedViewsQuery,
          variables: expect.objectContaining({ subscribedOnly: false, sort: 'NAME_ASC' }),
          data: {
            namespace: {
              savedViews: {
                nodes: expectedOrder.map((name) => expect.objectContaining({ name })),
              },
            },
          },
        }),
      );
    });

    it('orders numeric names naturally', async () => {
      const mockCache = buildSubscribedAwareCache([
        { id: 'gid://gitlab/SavedView/1', name: 'Sprint 2' },
        { id: 'gid://gitlab/SavedView/2', name: 'Sprint 10' },
      ]);
      const newView = { id: 'gid://gitlab/SavedView/3', name: 'Sprint 9' };
      const mutationData = { workItemSavedViewCreate: { savedView: newView, errors: [] } };

      mockMutate.mockResolvedValue({ data: mutationData });
      mockQuery.mockResolvedValue({ data: { namespace: { savedViews: { nodes: [] } } } });

      await saveSavedView({
        ...saveSavedViewParams,
        apolloClient: mockApolloClient,
        subscribedSavedViewLimit: 5,
      });

      const { update } = mockMutate.mock.calls[0][0];
      update(mockCache, { data: mutationData });

      expect(mockCache.writeQuery).toHaveBeenCalledWith(
        expect.objectContaining({
          variables: expect.objectContaining({ subscribedOnly: false, sort: 'NAME_ASC' }),
          data: {
            namespace: {
              savedViews: {
                nodes: ['Sprint 2', 'Sprint 9', 'Sprint 10'].map((name) =>
                  expect.objectContaining({ name }),
                ),
              },
            },
          },
        }),
      );
    });
  });
});

describe('saved view subscription cache updates', () => {
  const fullPath = 'test-group';
  const view1 = { id: 'gid://gitlab/SavedView/1', name: 'View 1', subscribed: true };
  const view2 = { id: 'gid://gitlab/SavedView/2', name: 'View 2', subscribed: true };
  const view3 = { id: 'gid://gitlab/SavedView/3', name: 'View 3', subscribed: false };

  const buildCache = ({ subscribed, all }) => ({
    readQuery: jest.fn(({ variables }) => {
      const nodes = variables.subscribedOnly ? subscribed : all;
      return nodes ? { namespace: { savedViews: { nodes } } } : null;
    }),
    writeQuery: jest.fn(),
  });

  const subscribedWrite = (nodes) => ({
    query: getSubscribedSavedViewsQuery,
    variables: { fullPath, subscribedOnly: true, sort: 'RELATIVE_POSITION' },
    data: { namespace: { savedViews: { nodes } } },
  });
  const allWrite = (nodes) => ({
    query: getSubscribedSavedViewsQuery,
    variables: { fullPath, subscribedOnly: false, sort: 'NAME_ASC' },
    data: { namespace: { savedViews: { nodes } } },
  });

  describe('updateCacheAfterViewRemoval', () => {
    it.each`
      action           | view     | expectedSubscribed | expectedAll
      ${'delete'}      | ${view1} | ${[view2]}         | ${[view2, view3]}
      ${'unsubscribe'} | ${view1} | ${[view2]}         | ${[{ ...view1, subscribed: false }, view2, view3]}
      ${'delete'}      | ${view3} | ${[view1, view2]}  | ${[view1, view2]}
    `(
      'updates both lists on $action of $view.name',
      ({ action, view, expectedSubscribed, expectedAll }) => {
        const cache = buildCache({ subscribed: [view1, view2], all: [view1, view2, view3] });

        updateCacheAfterViewRemoval({ cache, view, action, fullPath });

        expect(cache.writeQuery.mock.calls).toEqual([
          [subscribedWrite(expectedSubscribed)],
          [allWrite(expectedAll)],
        ]);
      },
    );

    it('removes the view from the full-list cache only', () => {
      const cache = buildCache({ subscribed: null, all: [view1, view2] });

      updateCacheAfterViewRemoval({ cache, view: view1, action: 'delete', fullPath });

      expect(cache.writeQuery.mock.calls).toEqual([[allWrite([view2])]]);
    });
  });

  describe('updateCacheAfterSubscribe', () => {
    it('appends to the subscribed list and marks the view as subscribed in the full list', () => {
      const cache = buildCache({ subscribed: [view1, view2], all: [view1, view2, view3] });

      updateCacheAfterSubscribe(cache, view3, fullPath);

      expect(cache.writeQuery.mock.calls).toEqual([
        [subscribedWrite([view1, view2, view3])],
        [allWrite([view1, view2, { ...view3, subscribed: true }])],
      ]);
    });

    it('appends the view to the subscribed-list cache only', () => {
      const cache = buildCache({ subscribed: [view1], all: null });

      updateCacheAfterSubscribe(cache, view3, fullPath);

      expect(cache.writeQuery.mock.calls).toEqual([[subscribedWrite([view1, view3])]]);
    });
  });
});

describe('updateCacheAfterViewReorder', () => {
  let mockCache;
  const fullPath = 'test-group';

  const mockViews = [
    { id: 'gid://gitlab/SavedView/1', name: 'View 1' },
    { id: 'gid://gitlab/SavedView/2', name: 'View 2' },
    { id: 'gid://gitlab/SavedView/3', name: 'View 3' },
  ];

  const buildCacheData = (views) => ({
    namespace: {
      savedViews: {
        nodes: views.map((v) => ({ ...v })),
      },
    },
  });

  beforeEach(() => {
    mockCache = {
      readQuery: jest.fn(),
      writeQuery: jest.fn(),
    };
  });

  it('moves a view after a reference view', () => {
    mockCache.readQuery.mockReturnValue(buildCacheData(mockViews));

    updateCacheAfterViewReorder({
      cache: mockCache,
      movedView: mockViews[2],
      referenceView: mockViews[0],
      position: 'after',
      fullPath,
    });

    const writtenData = mockCache.writeQuery.mock.calls[0][0].data;
    const reorderedIds = writtenData.namespace.savedViews.nodes.map((v) => v.id);

    expect(reorderedIds).toEqual([
      'gid://gitlab/SavedView/1',
      'gid://gitlab/SavedView/3',
      'gid://gitlab/SavedView/2',
    ]);
  });

  it('moves a view before a reference view', () => {
    mockCache.readQuery.mockReturnValue(buildCacheData(mockViews));

    updateCacheAfterViewReorder({
      cache: mockCache,
      movedView: mockViews[2],
      referenceView: mockViews[0],
      position: 'before',
      fullPath,
    });

    const writtenData = mockCache.writeQuery.mock.calls[0][0].data;
    const reorderedIds = writtenData.namespace.savedViews.nodes.map((v) => v.id);

    expect(reorderedIds).toEqual([
      'gid://gitlab/SavedView/3',
      'gid://gitlab/SavedView/1',
      'gid://gitlab/SavedView/2',
    ]);
  });

  describe('when the reference view is missing', () => {
    beforeEach(() => {
      mockCache.readQuery.mockReturnValue(buildCacheData(mockViews));
    });

    it('appends the moved view to the end', () => {
      updateCacheAfterViewReorder({
        cache: mockCache,
        movedView: mockViews[0],
        referenceView: { id: 'gid://gitlab/SavedView/999' },
        position: 'after',
        fullPath,
      });

      const writtenData = mockCache.writeQuery.mock.calls[0][0].data;
      const reorderedIds = writtenData.namespace.savedViews.nodes.map((v) => v.id);

      expect(reorderedIds).toEqual([
        'gid://gitlab/SavedView/2',
        'gid://gitlab/SavedView/3',
        'gid://gitlab/SavedView/1',
      ]);
    });
  });

  describe('when the moved view is missing', () => {
    beforeEach(() => {
      mockCache.readQuery.mockReturnValue(buildCacheData(mockViews));
    });

    it('preserves the view order', () => {
      updateCacheAfterViewReorder({
        cache: mockCache,
        movedView: { id: 'gid://gitlab/SavedView/999' },
        referenceView: mockViews[0],
        position: 'after',
        fullPath,
      });

      const writtenData = mockCache.writeQuery.mock.calls[0][0].data;
      const reorderedIds = writtenData.namespace.savedViews.nodes.map((v) => v.id);

      expect(reorderedIds).toEqual([
        'gid://gitlab/SavedView/1',
        'gid://gitlab/SavedView/2',
        'gid://gitlab/SavedView/3',
      ]);
    });
  });

  describe('when the saved view cache data is null', () => {
    beforeEach(() => {
      mockCache.readQuery.mockReturnValue(null);
    });

    it('does not write to cache', () => {
      updateCacheAfterViewReorder({
        cache: mockCache,
        movedView: mockViews[2],
        referenceView: mockViews[0],
        position: 'after',
        fullPath,
      });

      expect(mockCache.writeQuery).not.toHaveBeenCalled();
    });
  });

  it('updates both subscribedOnly true and false cache variants', () => {
    mockCache.readQuery.mockReturnValue(buildCacheData(mockViews));

    updateCacheAfterViewReorder({
      cache: mockCache,
      movedView: mockViews[2],
      referenceView: mockViews[0],
      position: 'after',
      fullPath,
    });

    expect(mockCache.readQuery).toHaveBeenCalledTimes(2);
    expect(mockCache.writeQuery).toHaveBeenCalledTimes(2);

    const firstCallVars = mockCache.readQuery.mock.calls[0][0].variables;
    const secondCallVars = mockCache.readQuery.mock.calls[1][0].variables;

    expect(firstCallVars.subscribedOnly).toBe(true);
    expect(firstCallVars.sort).toBe('RELATIVE_POSITION');
    expect(secondCallVars.subscribedOnly).toBe(false);
    expect(secondCallVars.sort).toBe('NAME_ASC');
  });
});

describe('reorderSavedView', () => {
  let mockApolloClient;
  let mockMutate;

  const movedView = { id: 'gid://gitlab/SavedView/3', name: 'View 3' };
  const referenceView = { id: 'gid://gitlab/SavedView/1', name: 'View 1' };

  beforeEach(() => {
    mockMutate = jest.fn().mockResolvedValue({});
    mockApolloClient = { mutate: mockMutate };
  });

  it('passes moveAfterId to the mutation for an after move', async () => {
    await reorderSavedView({
      apolloClient: mockApolloClient,
      movedView,
      referenceView,
      position: 'after',
      fullPath: 'test-group',
    });

    expect(mockMutate).toHaveBeenCalledWith(
      expect.objectContaining({
        variables: {
          input: {
            id: movedView.id,
            moveAfterId: referenceView.id,
          },
        },
      }),
    );
  });

  it('passes moveBeforeId to the mutation for a before move', async () => {
    await reorderSavedView({
      apolloClient: mockApolloClient,
      movedView,
      referenceView,
      position: 'before',
      fullPath: 'test-group',
    });

    expect(mockMutate).toHaveBeenCalledWith(
      expect.objectContaining({
        variables: {
          input: {
            id: movedView.id,
            moveBeforeId: referenceView.id,
          },
        },
      }),
    );
  });

  it('passes an update function for cache update', async () => {
    await reorderSavedView({
      apolloClient: mockApolloClient,
      movedView,
      referenceView,
      position: 'after',
      fullPath: 'test-group',
    });

    const mutateCall = mockMutate.mock.calls[0][0];
    expect(mutateCall.update).toBeInstanceOf(Function);
  });
});

describe('mapWorkItemWidgetsToIssuableFields', () => {
  const issue = {
    id: 'gid://gitlab/Issue/1',
    iid: '1',
    title: 'Old title',
    titleHtml: 'Old title',
    confidential: false,
    weight: 3,
    humanTimeEstimate: '1h',
    assignees: { nodes: [{ id: 'gid://gitlab/User/1' }] },
    labels: { nodes: [] },
    milestone: null,
    workItemType: { name: 'Issue' },
  };
  const workItem = {
    id: 'gid://gitlab/WorkItem/1',
    iid: '1',
    title: 'New title',
    titleHtml: 'New title',
    confidential: true,
    workItemType: { name: 'Issue' },
    features: {
      weight: { weight: 5 },
      labels: { labels: { nodes: [{ id: 'gid://gitlab/Label/1' }] } },
      milestone: { milestone: { id: 'gid://gitlab/Milestone/1' } },
      // Widgets selected with their type only. They must not clear cached values.
      assignees: { type: 'ASSIGNEES' },
      timeTracking: { type: 'TIME_TRACKING' },
    },
  };
  const list = { project: { issues: { nodes: [issue] } } };
  const boardList = {
    project: { board: { lists: { nodes: [{ issues: { nodes: [issue] } }] } } },
  };

  it('copies the widget values that the work item provides', () => {
    const { nodes } = mapWorkItemWidgetsToIssuableFields({ list, workItem, type: 'issue' }).project
      .issues;

    expect(nodes[0]).toMatchObject({
      title: 'New title',
      titleHtml: 'New title',
      confidential: true,
      type: 'ISSUE',
      weight: 5,
      labels: { nodes: [{ __persist: true, id: 'gid://gitlab/Label/1' }] },
      milestone: { __persist: true, id: 'gid://gitlab/Milestone/1' },
    });
  });

  it('keeps cached values for widgets that carry no data', () => {
    const { nodes } = mapWorkItemWidgetsToIssuableFields({ list, workItem, type: 'issue' }).project
      .issues;

    expect(nodes[0].assignees).toEqual(issue.assignees);
    expect(nodes[0].humanTimeEstimate).toBe('1h');
  });

  describe('when the time-tracking widget provides a readable estimate', () => {
    let withEstimate;

    beforeEach(() => {
      withEstimate = {
        ...workItem,
        features: { timeTracking: { humanReadableAttributes: { timeEstimate: '2h' } } },
      };
    });

    it('maps the human readable time estimate', () => {
      const { nodes } = mapWorkItemWidgetsToIssuableFields({
        list,
        workItem: withEstimate,
        type: 'issue',
      }).project.issues;

      expect(nodes[0].humanTimeEstimate).toBe('2h');
    });
  });

  describe('when the work item provides feature values', () => {
    let withFeatures;

    beforeEach(() => {
      withFeatures = {
        ...workItem,
        features: {
          weight: { weight: 8 },
          labels: { labels: { nodes: [{ id: 'gid://gitlab/Label/2' }] } },
          timeTracking: { humanReadableAttributes: { timeEstimate: '3h' } },
        },
      };
    });

    it('copies the values from `features`', () => {
      const { nodes } = mapWorkItemWidgetsToIssuableFields({
        list,
        workItem: withFeatures,
        type: 'issue',
      }).project.issues;

      expect(nodes[0]).toMatchObject({
        weight: 8,
        labels: { nodes: [{ __persist: true, id: 'gid://gitlab/Label/2' }] },
        humanTimeEstimate: '3h',
        assignees: issue.assignees,
      });
    });
  });

  it('updates the item inside a board list', () => {
    const result = mapWorkItemWidgetsToIssuableFields({
      list: boardList,
      workItem,
      isBoard: true,
      type: 'issue',
    });

    expect(result.project.board.lists.nodes[0].issues.nodes[0]).toMatchObject({
      title: 'New title',
      weight: 5,
      humanTimeEstimate: '1h',
    });
  });
});
