import { InMemoryCache } from '@apollo/client/core';
import gql from 'graphql-tag';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import {
  addListToBoard,
  evictListItemsAndCount,
  evictWorkItemForIssue,
  setError,
  updateIssueCountAndWeight,
} from '~/boards/graphql/cache_updates';
import { defaultClient } from '~/graphql_shared/issuable_client';
import setErrorMutation from '~/boards/graphql/client/set_error.mutation.graphql';

describe('addListToBoard', () => {
  const query = gql`
    query boardLists($fullPath: ID!) {
      project(fullPath: $fullPath) {
        id
        board {
          id
          lists {
            nodes {
              id
              position
            }
          }
        }
      }
    }
  `;
  const variables = { fullPath: 'gitlab-org/gitlab' };
  const boardList = (id, position) => ({ __typename: 'BoardList', id, position });

  const addList = ({ list, position }) => {
    const cache = new InMemoryCache();
    cache.writeQuery({
      query,
      variables,
      data: {
        project: {
          __typename: 'Project',
          id: '1',
          board: {
            __typename: 'Board',
            id: '1',
            lists: {
              __typename: 'BoardListConnection',
              nodes: [boardList('backlog', 0), boardList('first', 1), boardList('second', 2)],
            },
          },
        },
      },
    });

    addListToBoard({ query, variables, boardType: 'project', list, position, cache });

    return cache.readQuery({ query, variables }).project.board.lists.nodes;
  };

  it('appends a list without a position after the existing lists', () => {
    expect(addList({ list: boardList('new', 0), position: null })).toEqual([
      boardList('backlog', 0),
      boardList('first', 1),
      boardList('second', 2),
      boardList('new', 3),
    ]);
  });

  it('inserts the list at the position and moves the later lists along', () => {
    expect(addList({ list: boardList('new', 1), position: 1 })).toEqual([
      boardList('backlog', 0),
      boardList('new', 1),
      boardList('first', 2),
      boardList('second', 3),
    ]);
  });
});

describe('updateIssueCountAndWeight', () => {
  const issue = { weight: 2 };
  const listData = {
    boardList: { id: 'gid://gitlab/List/1', issuesCount: 3, totalIssueWeight: 5 },
  };

  // Mimics ApolloCache.updateQuery: runs the updater with the cached data, or null when
  // the query is not in the cache, and records what it returns.
  const createCache = (cachedData) => {
    const written = [];
    return {
      written,
      updateQuery: jest.fn((options, update) => {
        const result = update(cachedData);
        if (result) written.push(result);
      }),
    };
  };

  describe('when both lists are cached', () => {
    let cache;

    beforeEach(() => {
      cache = createCache(listData);
      updateIssueCountAndWeight({ fromListId: 'from', toListId: 'to', issuable: issue, cache });
    });

    it('updates the counts of both lists', () => {
      expect(cache.written).toEqual([
        { boardList: { ...listData.boardList, issuesCount: 2, totalIssueWeight: 3 } },
        { boardList: { ...listData.boardList, issuesCount: 4, totalIssueWeight: 7 } },
      ]);
    });
  });

  it('keeps a count and weight that timed out on the server unknown', () => {
    const timedOut = {
      boardList: { ...listData.boardList, issuesCount: null, totalIssueWeight: null },
    };
    const cache = createCache(timedOut);

    updateIssueCountAndWeight({ fromListId: 'from', toListId: 'to', issuable: issue, cache });

    expect(cache.written).toEqual([timedOut, timedOut]);
  });

  describe('when a list is not in the cache yet', () => {
    let cache;

    beforeEach(() => {
      cache = createCache(null);
    });

    it('does not throw or write', () => {
      expect(() =>
        updateIssueCountAndWeight({ fromListId: 'from', toListId: 'to', issuable: issue, cache }),
      ).not.toThrow();
      expect(cache.written).toEqual([]);
    });
  });
});

describe('evictListItemsAndCount', () => {
  const issueListsQuery = gql`
    query issueLists {
      lists {
        id
        title
        issues {
          count
        }
        issuesCount
      }
    }
  `;
  const epicListsQuery = gql`
    query epicLists {
      lists {
        id
        title
        epics {
          count
        }
        metadata {
          epicsCount
        }
      }
    }
  `;

  const issueList = (id) => ({
    __typename: 'BoardList',
    id,
    title: 'To Do',
    issues: { __typename: 'IssueConnection', count: 1 },
    issuesCount: 1,
  });
  const epicList = (id) => ({
    __typename: 'EpicList',
    id,
    title: 'To Do',
    epics: { __typename: 'EpicConnection', count: 1 },
    metadata: { __typename: 'EpicListMetadata', epicsCount: 1 },
  });

  const seedCache = (query, lists) => {
    const cache = new InMemoryCache();
    cache.writeQuery({ query, data: { lists } });
    return cache;
  };

  it('evicts the issues and count of the given issue lists only', () => {
    const cache = seedCache(issueListsQuery, [issueList('1'), issueList('2')]);

    evictListItemsAndCount({ cache, issuableType: 'issue', listIds: ['1'] });

    expect(cache.extract()).toMatchObject({
      'BoardList:1': { __typename: 'BoardList', id: '1', title: 'To Do' },
      'BoardList:2': issueList('2'),
    });
    expect(cache.extract()['BoardList:1']).not.toHaveProperty('issues');
    expect(cache.extract()['BoardList:1']).not.toHaveProperty('issuesCount');
  });

  it('evicts the epics and metadata of the given epic lists', () => {
    const cache = seedCache(epicListsQuery, [epicList('1'), epicList('2')]);

    evictListItemsAndCount({ cache, issuableType: 'epic', listIds: ['1'] });

    expect(cache.extract()['EpicList:1']).toEqual({
      __typename: 'EpicList',
      id: '1',
      title: 'To Do',
    });
    expect(cache.extract()['EpicList:2']).toEqual(epicList('2'));
  });
});

describe('evictWorkItemForIssue', () => {
  const workItemQuery = gql`
    query workItem {
      workItem {
        id
        state
      }
    }
  `;

  const seedCache = (id) => {
    const cache = new InMemoryCache();
    cache.writeQuery({
      query: workItemQuery,
      data: { workItem: { __typename: 'WorkItem', id, state: 'OPEN' } },
    });
    return cache;
  };

  it('evicts the work item that shares the issue id', () => {
    const cache = seedCache('gid://gitlab/WorkItem/436');

    evictWorkItemForIssue({ cache, issueId: 'gid://gitlab/Issue/436' });

    expect(cache.extract()['WorkItem:gid://gitlab/WorkItem/436']).toBeUndefined();
  });

  describe('when the issuable has no id, as in an optimistic response', () => {
    let cache;

    beforeEach(() => {
      cache = seedCache('gid://gitlab/WorkItem/436');

      evictWorkItemForIssue({ cache, issueId: undefined });
    });

    it('does nothing', () => {
      expect(cache.extract()['WorkItem:gid://gitlab/WorkItem/436']).toMatchObject({
        id: 'gid://gitlab/WorkItem/436',
        state: 'OPEN',
      });
    });
  });

  it('does nothing for an epic id, which names a different record', () => {
    const cache = seedCache('gid://gitlab/WorkItem/436');

    evictWorkItemForIssue({ cache, issueId: 'gid://gitlab/Epic/436' });

    expect(cache.extract()['WorkItem:gid://gitlab/WorkItem/436']).toMatchObject({
      id: 'gid://gitlab/WorkItem/436',
      state: 'OPEN',
    });
  });

  it('leaves work items with a different id in the cache', () => {
    const cache = seedCache('gid://gitlab/WorkItem/437');

    evictWorkItemForIssue({ cache, issueId: 'gid://gitlab/Issue/436' });

    expect(cache.extract()['WorkItem:gid://gitlab/WorkItem/437']).toMatchObject({
      id: 'gid://gitlab/WorkItem/437',
      state: 'OPEN',
    });
  });
});

describe('setError', () => {
  let sentryCaptureExceptionSpy;
  const errorMessage = 'Error';
  const error = new Error(errorMessage);

  beforeEach(() => {
    jest.spyOn(defaultClient, 'mutate').mockResolvedValue();
    sentryCaptureExceptionSpy = jest.spyOn(Sentry, 'captureException');
  });

  it('calls setErrorMutation and capture Sentry error', () => {
    setError({ message: errorMessage, error });

    expect(defaultClient.mutate).toHaveBeenCalledWith({
      mutation: setErrorMutation,
      variables: { error: errorMessage },
    });

    expect(sentryCaptureExceptionSpy).toHaveBeenCalledWith(error);
  });

  describe('when captureError is false', () => {
    beforeEach(() => {
      setError({ message: errorMessage, error, captureError: false });
    });

    it('does not capture Sentry error', () => {
      expect(defaultClient.mutate).toHaveBeenCalledWith({
        mutation: setErrorMutation,
        variables: { error: errorMessage },
      });

      expect(sentryCaptureExceptionSpy).not.toHaveBeenCalled();
    });
  });
});
