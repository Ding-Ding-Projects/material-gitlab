import {
  nextPageParams,
  prevPageParams,
  initialPaginationParams,
  paginationMethodsFor,
  reactivePaginationMethods,
  initialKeyedPaginationParams,
  keyedPaginationMethods,
} from 'ee/ai/catalog/pagination_utils';
import { PAGE_SIZE } from 'ee/ai/catalog/constants';

describe('AI Catalog Pagination Utils', () => {
  describe('nextPageParams', () => {
    it('returns params for the next page', () => {
      const pageInfo = { endCursor: 'cursor_abc' };

      expect(nextPageParams(pageInfo)).toEqual({
        before: null,
        after: 'cursor_abc',
        first: PAGE_SIZE,
        last: null,
      });
    });
  });

  describe('prevPageParams', () => {
    it('returns params for the previous page', () => {
      const pageInfo = { startCursor: 'cursor_xyz' };

      expect(prevPageParams(pageInfo)).toEqual({
        after: null,
        before: 'cursor_xyz',
        first: null,
        last: PAGE_SIZE,
      });
    });
  });

  describe('initialPaginationParams', () => {
    it('returns the initial pagination state', () => {
      expect(initialPaginationParams()).toEqual({
        before: null,
        after: null,
        first: PAGE_SIZE,
        last: null,
      });
    });

    it('returns a new object on each call', () => {
      expect(initialPaginationParams()).not.toBe(initialPaginationParams());
    });
  });

  describe('initialKeyedPaginationParams', () => {
    it('returns a distinct set of initial params for each key', () => {
      const params = initialKeyedPaginationParams(['managed', 'catalog', 'group']);

      expect(params).toEqual({
        managed: initialPaginationParams(),
        catalog: initialPaginationParams(),
        group: initialPaginationParams(),
      });
      expect(new Set(Object.values(params)).size).toBe(3);
    });
  });

  describe('keyedPaginationMethods', () => {
    let context;

    const initialParams = { after: null, before: null, first: 20, last: null };
    const managedParams = { ...initialParams, after: 'managed-end' };
    const catalogParams = { before: 'catalog-start', after: null, first: null, last: 20 };
    const groupParams = { ...initialParams, after: 'group-end' };

    beforeEach(() => {
      context = {
        pageInfo: {
          managed: { endCursor: 'managed-next' },
          catalog: { startCursor: 'catalog-prev' },
          group: { endCursor: 'group-next', startCursor: 'group-prev' },
        },
        paginationVariables: { managed: managedParams, catalog: catalogParams, group: groupParams },
      };
    });

    it('handleNextPage updates only the requested key', () => {
      keyedPaginationMethods.handleNextPage.call(context, 'managed');

      expect(context.paginationVariables).toEqual({
        managed: { ...initialParams, after: 'managed-next' },
        catalog: catalogParams,
        group: groupParams,
      });
    });

    it('handlePrevPage updates only the requested key', () => {
      keyedPaginationMethods.handlePrevPage.call(context, 'catalog');

      expect(context.paginationVariables).toEqual({
        managed: managedParams,
        catalog: { ...catalogParams, before: 'catalog-prev' },
        group: groupParams,
      });
    });

    it('resetPagination resets only the requested key', () => {
      keyedPaginationMethods.resetPagination.call(context, 'managed');

      expect(context.paginationVariables).toEqual({
        managed: initialParams,
        catalog: catalogParams,
        group: groupParams,
      });
    });

    it('resetPagination resets all keys without an argument', () => {
      keyedPaginationMethods.resetPagination.call(context);

      expect(context.paginationVariables).toEqual({
        managed: initialParams,
        catalog: initialParams,
        group: initialParams,
      });
    });
  });

  describe('paginationMethodsFor', () => {
    let context;
    let methods;

    beforeEach(() => {
      context = {
        pageInfo: { endCursor: 'end_abc', startCursor: 'start_xyz' },
        $apollo: {
          queries: {
            myQuery: {
              variables: { search: 'test' },
              refetch: jest.fn(),
            },
          },
        },
      };
      methods = paginationMethodsFor('myQuery');
    });

    it('handleNextPage refetches with next page params', () => {
      methods.handleNextPage.call(context);

      expect(context.$apollo.queries.myQuery.refetch).toHaveBeenCalledWith({
        search: 'test',
        before: null,
        after: 'end_abc',
        first: PAGE_SIZE,
        last: null,
      });
    });

    it('handlePrevPage refetches with previous page params', () => {
      methods.handlePrevPage.call(context);

      expect(context.$apollo.queries.myQuery.refetch).toHaveBeenCalledWith({
        search: 'test',
        after: null,
        before: 'start_xyz',
        first: null,
        last: PAGE_SIZE,
      });
    });
  });

  describe('reactivePaginationMethods', () => {
    let context;

    beforeEach(() => {
      context = {
        pageInfo: { endCursor: 'end_abc', startCursor: 'start_xyz' },
        paginationVariables: {},
      };
    });

    it('handleNextPage sets paginationVariables to next page params', () => {
      reactivePaginationMethods.handleNextPage.call(context);

      expect(context.paginationVariables).toEqual({
        before: null,
        after: 'end_abc',
        first: PAGE_SIZE,
        last: null,
      });
    });

    it('handlePrevPage sets paginationVariables to previous page params', () => {
      reactivePaginationMethods.handlePrevPage.call(context);

      expect(context.paginationVariables).toEqual({
        after: null,
        before: 'start_xyz',
        first: null,
        last: PAGE_SIZE,
      });
    });

    it('resetPagination sets paginationVariables to initial state', () => {
      context.paginationVariables = { after: 'something' };
      reactivePaginationMethods.resetPagination.call(context);

      expect(context.paginationVariables).toEqual({
        before: null,
        after: null,
        first: PAGE_SIZE,
        last: null,
      });
    });
  });
});
