import {
  ALL_ITEMS_DEFAULT_FILTER_TOKENS,
  filtersChanged,
  sortChanged,
  viewModeChanged,
  preferencesChanged,
} from '~/work_items/list/view_change_detection';

describe('view change detection', () => {
  const stateToken = { type: 'state', value: { data: 'opened', operator: '=' } };
  const labelToken = { type: 'label', value: { data: 'bug', operator: '=' } };

  describe('ALL_ITEMS_DEFAULT_FILTER_TOKENS', () => {
    it('is a single open-state token', () => {
      expect(ALL_ITEMS_DEFAULT_FILTER_TOKENS).toEqual([
        { type: 'state', value: { data: 'opened', operator: '=' } },
      ]);
    });
  });

  describe('filtersChanged', () => {
    it('ignores filter token order', () => {
      expect(
        filtersChanged({
          filterTokens: [stateToken, labelToken],
          baselineTokens: [labelToken, stateToken],
        }),
      ).toBe(false);
    });

    it('detects an added filter token', () => {
      expect(
        filtersChanged({ filterTokens: [stateToken, labelToken], baselineTokens: [stateToken] }),
      ).toBe(true);
    });

    it('ignores the filter token ID', () => {
      expect(
        filtersChanged({
          filterTokens: [{ ...stateToken, id: 'abc' }],
          baselineTokens: [stateToken],
        }),
      ).toBe(false);
    });

    it('drops empty filtered-search terms before comparing', () => {
      const emptySearch = { type: 'filtered-search-term', value: { data: '' } };

      expect(
        filtersChanged({ filterTokens: [stateToken, emptySearch], baselineTokens: [stateToken] }),
      ).toBe(false);
    });

    it('ignores the order of filter tokens of the same type', () => {
      const anyLabelToken = { type: 'label', value: { data: ['Blue', 'Rose'], operator: '||' } };

      expect(
        filtersChanged({
          filterTokens: [stateToken, anyLabelToken, labelToken],
          baselineTokens: [stateToken, labelToken, anyLabelToken],
        }),
      ).toBe(false);
    });

    it('ignores the order of multi-select filter values', () => {
      expect(
        filtersChanged({
          filterTokens: [{ type: 'label', value: { data: ['Blue', 'Rose'], operator: '||' } }],
          baselineTokens: [{ type: 'label', value: { data: ['Rose', 'Blue'], operator: '||' } }],
        }),
      ).toBe(false);
    });

    it('detects a different multi-select filter value', () => {
      expect(
        filtersChanged({
          filterTokens: [{ type: 'label', value: { data: ['Blue', 'Rose'], operator: '||' } }],
          baselineTokens: [{ type: 'label', value: { data: ['Blue'], operator: '||' } }],
        }),
      ).toBe(true);
    });

    it('ignores the current search-term operator (normalized to undefined before comparing)', () => {
      expect(
        filtersChanged({
          filterTokens: [{ type: 'filtered-search-term', value: { data: 'foo', operator: '=' } }],
          baselineTokens: [
            { type: 'filtered-search-term', value: { data: 'foo', operator: undefined } },
          ],
        }),
      ).toBe(false);
    });
  });

  describe('sortChanged', () => {
    describe.each`
      sortKey           | baselineSortKey   | expected
      ${'CREATED_DESC'} | ${'CREATED_DESC'} | ${false}
      ${'CREATED_DESC'} | ${'UPDATED_DESC'} | ${true}
    `(
      'when sortKey=$sortKey and baseline=$baselineSortKey',
      ({ sortKey, baselineSortKey, expected }) => {
        it(`returns ${expected}`, () => {
          expect(sortChanged({ sortKey, baselineSortKey })).toBe(expected);
        });
      },
    );
  });

  describe('viewModeChanged', () => {
    describe.each`
      viewMode   | baselineViewMode | expected
      ${'LIST'}  | ${'LIST'}        | ${false}
      ${'BOARD'} | ${'LIST'}        | ${true}
    `(
      'when viewMode=$viewMode and baseline=$baselineViewMode',
      ({ viewMode, baselineViewMode, expected }) => {
        it(`returns ${expected}`, () => {
          expect(viewModeChanged({ viewMode, baselineViewMode })).toBe(expected);
        });
      },
    );
  });

  describe('preferencesChanged', () => {
    it('returns false for matching preferences', () => {
      expect(
        preferencesChanged({
          currentPreferences: { hiddenMetadataKeys: ['labels'] },
          baselinePreferences: { hiddenMetadataKeys: ['labels'] },
        }),
      ).toBe(false);
    });

    it('returns true for different preferences', () => {
      expect(
        preferencesChanged({
          currentPreferences: { hiddenMetadataKeys: ['labels'] },
          baselinePreferences: { hiddenMetadataKeys: [] },
        }),
      ).toBe(true);
    });

    it('detects different collapsed groups', () => {
      expect(
        preferencesChanged({
          currentPreferences: { collapsedGroups: ['status:gid://gitlab/Status/1'] },
          baselinePreferences: { collapsedGroups: [] },
        }),
      ).toBe(true);
    });

    it('returns false for matching collapsed groups', () => {
      expect(
        preferencesChanged({
          currentPreferences: { collapsedGroups: ['status:gid://gitlab/Status/1'] },
          baselinePreferences: { collapsedGroups: ['status:gid://gitlab/Status/1'] },
        }),
      ).toBe(false);
    });

    it('detects different visible groups', () => {
      expect(
        preferencesChanged({
          currentPreferences: { visibleGroups: ['status:gid://gitlab/Status/1'] },
          baselinePreferences: { visibleGroups: null },
        }),
      ).toBe(true);
    });

    it('returns false for matching visible groups', () => {
      expect(
        preferencesChanged({
          currentPreferences: { visibleGroups: ['status:gid://gitlab/Status/1'] },
          baselinePreferences: { visibleGroups: ['status:gid://gitlab/Status/1'] },
        }),
      ).toBe(false);
    });

    it('detects different group order', () => {
      expect(
        preferencesChanged({
          currentPreferences: {
            groupOrder: ['status:gid://gitlab/Status/2', 'status:gid://gitlab/Status/1'],
          },
          baselinePreferences: {
            groupOrder: ['status:gid://gitlab/Status/1', 'status:gid://gitlab/Status/2'],
          },
        }),
      ).toBe(true);
    });

    it('returns false for matching group order', () => {
      expect(
        preferencesChanged({
          currentPreferences: { groupOrder: ['status:gid://gitlab/Status/1'] },
          baselinePreferences: { groupOrder: ['status:gid://gitlab/Status/1'] },
        }),
      ).toBe(false);
    });

    it('detects different table column order', () => {
      expect(
        preferencesChanged({
          currentPreferences: { tableColumnOrder: ['status', 'reference'] },
          baselinePreferences: { tableColumnOrder: ['reference', 'status'] },
        }),
      ).toBe(true);
    });

    it('returns false for matching table column order', () => {
      expect(
        preferencesChanged({
          currentPreferences: { tableColumnOrder: ['status', 'reference'] },
          baselinePreferences: { tableColumnOrder: ['status', 'reference'] },
        }),
      ).toBe(false);
    });

    it('treats missing tracked keys as empty arrays, visibleGroups as null, and showEmptyGroups as true', () => {
      expect(
        preferencesChanged({
          currentPreferences: {
            hiddenMetadataKeys: [],
            tableColumnOrder: [],
            visibleGroups: null,
            showEmptyGroups: true,
          },
          baselinePreferences: {},
        }),
      ).toBe(false);
    });

    it('detects different show-empty-groups settings', () => {
      expect(
        preferencesChanged({
          currentPreferences: { showEmptyGroups: false },
          baselinePreferences: { showEmptyGroups: true },
        }),
      ).toBe(true);
    });

    it('returns false for matching show-empty-groups settings', () => {
      expect(
        preferencesChanged({
          currentPreferences: { showEmptyGroups: false },
          baselinePreferences: { showEmptyGroups: false },
        }),
      ).toBe(false);
    });

    it('detects different group sort settings', () => {
      expect(
        preferencesChanged({
          currentPreferences: { groupSort: 'desc' },
          baselinePreferences: { groupSort: 'asc' },
        }),
      ).toBe(true);
    });

    it('returns false for matching group sort settings', () => {
      expect(
        preferencesChanged({
          currentPreferences: { groupSort: 'desc' },
          baselinePreferences: { groupSort: 'desc' },
        }),
      ).toBe(false);
    });
  });
});
