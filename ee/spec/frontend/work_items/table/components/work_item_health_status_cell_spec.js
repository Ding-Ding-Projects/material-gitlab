import { GlCollapsibleListbox } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import IssueHealthStatus from 'ee/issues/components/issue_health_status.vue';
import WorkItemHealthStatusCell from 'ee/work_items/table/components/work_item_health_status_cell.vue';
import updateWorkItemMutation from '~/work_items/graphql/update_work_item.mutation.graphql';
import { STATE_CLOSED } from '~/work_items/constants';
import { buildHealthStatusWidget, buildWorkItemNode } from 'jest/work_items/board/mock_data';
import { updateWorkItemMutationResponse } from 'jest/work_items/mock_data';

Vue.use(VueApollo);

describe('WorkItemHealthStatusCell', () => {
  let wrapper;
  let mutationHandler;
  let mockToast;

  const buildItem = (healthStatus) =>
    buildWorkItemNode(1, {
      features: {
        __typename: 'WorkItemFeatures',
        healthStatus: buildHealthStatusWidget(healthStatus),
      },
    });

  const item = buildItem('onTrack');

  const findCell = () => wrapper.findByTestId('cell-health-status');
  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findDisplayValue = () => wrapper.findByTestId('health-status-value');
  const findEmptyValue = () => wrapper.findByTestId('health-status-empty');

  const createComponent = ({ props = {} } = {}) => {
    wrapper = mountExtended(WorkItemHealthStatusCell, {
      apolloProvider: createMockApollo([[updateWorkItemMutation, mutationHandler]]),
      propsData: { item, ...props },
      mocks: { $toast: mockToast },
    });
  };

  const startEditing = async () => {
    await findCell().trigger('click');
    await nextTick();
  };

  const selectAndClose = async (value) => {
    findListbox().vm.$emit('select', value);
    await nextTick();
    findListbox().vm.$emit('hidden');
    await waitForPromises();
  };

  beforeEach(() => {
    mutationHandler = jest.fn().mockResolvedValue(updateWorkItemMutationResponse);
    mockToast = { show: jest.fn() };
  });

  describe('with a health status', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the current health status without a tooltip', () => {
      expect(findDisplayValue().findComponent(IssueHealthStatus).props()).toMatchObject({
        healthStatus: 'onTrack',
        disableTooltip: true,
      });
    });

    it('shows the pointer cursor like the other editable cells', () => {
      expect(findDisplayValue().classes()).toContain('!gl-cursor-pointer');
    });

    it('does not render the listbox', () => {
      expect(findListbox().exists()).toBe(false);
    });
  });

  describe('without a health status', () => {
    beforeEach(() => {
      createComponent({ props: { item: buildItem(null) } });
    });

    it('renders an empty cell', () => {
      expect(findDisplayValue().exists()).toBe(false);
      expect(findEmptyValue().exists()).toBe(true);
    });
  });

  describe('when the work item type does not support health status', () => {
    beforeEach(async () => {
      createComponent({
        props: {
          item: buildWorkItemNode(2, { features: { __typename: 'WorkItemFeatures' } }),
        },
      });
      await startEditing();
    });

    it('renders an empty cell', () => {
      expect(findEmptyValue().exists()).toBe(true);
    });

    it('does not enter edit mode', () => {
      expect(findListbox().exists()).toBe(false);
    });
  });

  describe('when the work item is closed', () => {
    beforeEach(async () => {
      createComponent({ props: { item: { ...item, state: STATE_CLOSED } } });
      await startEditing();
    });

    it('does not enter edit mode', () => {
      expect(findListbox().exists()).toBe(false);
      expect(findDisplayValue().exists()).toBe(true);
    });
  });

  describe('edit mode', () => {
    beforeEach(async () => {
      createComponent();
      await startEditing();
    });

    it('renders the options and toggle without nested buttons', () => {
      const options = wrapper.findAllByTestId('health-status-option');

      expect(options.wrappers.map((option) => option.text())).toEqual([
        'On track',
        'Needs attention',
        'At risk',
      ]);
      expect(wrapper.findByTestId('toggle-health-status').text()).toBe('On track');
      expect(findListbox().find('[role="option"] button').exists()).toBe(false);
      expect(findListbox().find('[role="button"] button').exists()).toBe(false);
    });

    it('opens a single-select listbox without search, with the current status selected', () => {
      expect(findListbox().props()).toMatchObject({
        multiple: false,
        selected: 'onTrack',
        searchable: false,
        headerText: 'Select health status',
        resetButtonLabel: 'Clear',
      });
    });

    it('lists every health status', () => {
      const values = findListbox()
        .props('items')
        .flatMap((group) => group.options ?? [group])
        .map((option) => option.value);

      expect(values).toEqual(['onTrack', 'needsAttention', 'atRisk']);
    });
  });

  describe('saving', () => {
    beforeEach(async () => {
      createComponent();
      await startEditing();
    });

    it('updates the health status', async () => {
      await selectAndClose('atRisk');

      expect(mutationHandler).toHaveBeenCalledWith({
        input: { id: item.id, healthStatusWidget: { healthStatus: 'atRisk' } },
      });
      expect(findListbox().exists()).toBe(false);
    });

    it('clears the health status on reset', async () => {
      findListbox().vm.$emit('reset');
      await nextTick();
      findListbox().vm.$emit('hidden');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledWith({
        input: { id: item.id, healthStatusWidget: { healthStatus: null } },
      });
    });

    it('does not save an unchanged status', async () => {
      findListbox().vm.$emit('hidden');
      await waitForPromises();

      expect(mutationHandler).not.toHaveBeenCalled();
      expect(findListbox().exists()).toBe(false);
    });
  });

  describe('when the update fails', () => {
    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      mutationHandler = jest.fn().mockResolvedValue({
        data: { workItemUpdate: { errors: ['Something went wrong'], workItem: null } },
      });
      createComponent();
      await startEditing();
      await selectAndClose('atRisk');
    });

    it('shows a toast and leaves edit mode', () => {
      expect(mockToast.show).toHaveBeenCalledWith(
        'Something went wrong while updating the health status.',
      );
      expect(findListbox().exists()).toBe(false);
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalled();
    });
  });
});
