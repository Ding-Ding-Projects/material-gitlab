import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import WorkItemTableCell from '~/work_items/table/components/work_item_table_cell.vue';
import WorkItemTableRow from '~/work_items/table/components/work_item_table_row.vue';
import {
  COLUMN_HEALTH_STATUS,
  COLUMN_ITERATION,
  TABLE_COLUMNS,
} from '~/work_items/table/constants';
import WorkItemHealthStatusCell from 'ee/work_items/table/components/work_item_health_status_cell.vue';
import WorkItemIterationCell from 'ee/work_items/table/components/work_item_iteration_cell.vue';
import { buildWorkItemNode } from 'jest/work_items/board/mock_data';

describe('WorkItemTableRow (EE)', () => {
  let wrapper;

  const item = buildWorkItemNode(1, { title: 'Some work item' });

  const createComponent = ({ columns }) => {
    wrapper = shallowMountExtended(WorkItemTableRow, {
      propsData: { item, columns },
      provide: { rootPageFullPath: 'group' },
      stubs: {
        AsyncComponentWrapper: false,
        WorkItemHealthStatusCell: true,
        WorkItemIterationCell: true,
      },
    });
  };

  describe.each`
    column                  | cellComponent
    ${COLUMN_ITERATION}     | ${WorkItemIterationCell}
    ${COLUMN_HEALTH_STATUS} | ${WorkItemHealthStatusCell}
  `('$column column', ({ column, cellComponent }) => {
    beforeEach(async () => {
      createComponent({ columns: TABLE_COLUMNS.filter(({ key }) => key === column) });
      await waitForPromises();
    });

    it('renders its own cell with the work item', () => {
      expect(wrapper.findComponent(cellComponent).props('item')).toBe(item);
    });

    it('does not render the shared cell for it', () => {
      expect(wrapper.findAllComponents(WorkItemTableCell)).toHaveLength(0);
    });
  });
});
