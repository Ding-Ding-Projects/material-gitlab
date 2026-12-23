<script>
import { GlIcon } from '@gitlab/ui';
import IssueHealthStatus from 'ee/issues/components/issue_health_status.vue';
import {
  healthStatusColorMap,
  healthStatusDropdownOptions,
  healthStatusIconMap,
} from 'ee/sidebar/constants';
import { STATE_CLOSED } from '~/work_items/constants';
import { findHealthStatusWidget } from '~/work_items/utils';
import { EDIT_TRIGGER_CELL } from '~/work_items/table/constants';
import CellListboxEditor from '~/work_items/table/components/editable_cell/cell_listbox_editor.vue';
import WorkItemEditableCell from '~/work_items/table/components/editable_cell/work_item_editable_cell.vue';

export default {
  name: 'WorkItemHealthStatusCell',
  components: {
    CellListboxEditor,
    GlIcon,
    IssueHealthStatus,
    WorkItemEditableCell,
  },
  props: {
    item: {
      type: Object,
      required: true,
    },
  },
  computed: {
    // Health status is locked once a work item is closed, as in the sidebar.
    canEdit() {
      return Boolean(findHealthStatusWidget(this.item)) && this.item.state !== STATE_CLOSED;
    },
    healthStatus() {
      return findHealthStatusWidget(this.item)?.healthStatus ?? null;
    },
    selectedOptions() {
      return healthStatusDropdownOptions.filter((option) => option.value === this.healthStatus);
    },
  },
  methods: {
    healthStatusInput(selected) {
      const healthStatus = selected ?? null;
      return healthStatus === this.healthStatus ? null : { healthStatusWidget: { healthStatus } };
    },
    // The listbox has closed by now, so the cell leaves edit mode whether or not the save worked.
    async submit(selected, { save, cancel }) {
      await save(this.healthStatusInput(selected));
      cancel();
    },
  },
  EDIT_TRIGGER_CELL,
  healthStatusColorMap,
  healthStatusDropdownOptions,
  healthStatusIconMap,
};
</script>

<template>
  <work-item-editable-cell
    :item="item"
    :can-edit="canEdit"
    :edit-trigger="$options.EDIT_TRIGGER_CELL"
    :saving-text="s__('WorkItem|Saving health status')"
    :error-message="s__('WorkItem|Something went wrong while updating the health status.')"
    class="gl-w-full gl-px-4 gl-py-3"
    data-testid="cell-health-status"
  >
    <template #display>
      <issue-health-status
        v-if="healthStatus"
        display-as-text
        disable-tooltip
        text-size="sm"
        :health-status="healthStatus"
        class="!gl-cursor-pointer"
        data-testid="health-status-value"
      />
      <span v-else class="gl-h-5" data-testid="health-status-empty"></span>
    </template>

    <template #editor="editor">
      <cell-listbox-editor
        :items="$options.healthStatusDropdownOptions"
        :selected-options="selectedOptions"
        :searchable="false"
        :is-saving="editor.isSaving"
        :header-text="s__('WorkItem|Select health status')"
        :reset-button-label="s__('WorkItem|Clear')"
        @submit="submit($event, editor)"
      >
        <template #toggle="{ accessibilityAttributes, pickedOptions }">
          <div
            role="button"
            tabindex="0"
            class="gl-flex gl-h-5 gl-w-full gl-min-w-0 gl-cursor-pointer gl-items-center gl-text-left gl-text-sm"
            v-bind="accessibilityAttributes"
          >
            <span
              v-if="pickedOptions.length"
              class="gl-inline-flex gl-items-center"
              :class="$options.healthStatusColorMap[pickedOptions[0].value]"
              data-testid="toggle-health-status"
            >
              <gl-icon
                :name="$options.healthStatusIconMap[pickedOptions[0].value]"
                :size="16"
                class="gl-mr-2"
              />{{ pickedOptions[0].text }}
            </span>
          </div>
        </template>
        <template #list-item="{ item: option }">
          <span
            class="gl-inline-flex gl-items-center gl-text-sm"
            :class="$options.healthStatusColorMap[option.value]"
            data-testid="health-status-option"
          >
            <gl-icon
              :name="$options.healthStatusIconMap[option.value]"
              :size="16"
              class="gl-mr-2"
            />{{ option.text }}
          </span>
        </template>
      </cell-listbox-editor>
    </template>
  </work-item-editable-cell>
</template>
