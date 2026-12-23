<script>
import fuzzaldrinPlus from 'fuzzaldrin-plus';
import { GlCollapsibleListbox } from '@gitlab/ui';
import { __ } from '~/locale';

export default {
  name: 'ServiceDeskTemplateDropdown',
  components: {
    GlCollapsibleListbox,
  },
  props: {
    selectedTemplate: {
      type: String,
      required: false,
      default: '',
    },
    templates: {
      type: Array,
      required: true,
    },
    selectedFileTemplateProjectId: {
      type: Number,
      required: false,
      default: null,
    },
  },
  emits: ['change'],
  data() {
    return {
      searchTerm: '',
    };
  },
  computed: {
    templateGroups() {
      const groups = [];
      for (let i = 0; i < this.templates.length; i += 2) {
        groups.push({ text: this.templates[i], templates: this.templates[i + 1] });
      }
      return groups;
    },
    items() {
      return this.templateGroups
        .map(({ text, templates }) => {
          const matchedTemplates = this.searchTerm
            ? fuzzaldrinPlus.filter(templates, this.searchTerm, { key: 'name' })
            : templates;

          return {
            text,
            options: matchedTemplates.map((template) => ({
              value: this.templateValue(text, template),
              text: template.name,
            })),
          };
        })
        .filter(({ options }) => options.length > 0);
    },
    selectedValue() {
      for (const { text, templates } of this.templateGroups) {
        const match = templates.find(
          (template) =>
            template.name === this.selectedTemplate &&
            (this.selectedFileTemplateProjectId === null ||
              template.project_id === this.selectedFileTemplateProjectId),
        );
        if (match) return this.templateValue(text, match);
      }
      return null;
    },
  },
  methods: {
    templateValue(groupText, template) {
      return JSON.stringify([groupText, template.project_id, template.key]);
    },
    onSearch(searchTerm) {
      this.searchTerm = searchTerm.trim();
    },
    onSelect(value) {
      const { template } = this.templateGroups
        .flatMap(({ text, templates }) => templates.map((item) => ({ text, template: item })))
        .find(({ text, template: item }) => this.templateValue(text, item) === value);

      this.$emit('change', {
        selectedFileTemplateProjectId: template.project_id,
        selectedTemplate: template.key,
      });
    },
    onReset() {
      this.$refs.listbox.closeAndFocus();
      this.$emit('change', {
        selectedFileTemplateProjectId: null,
        selectedTemplate: null,
      });
    },
  },
  i18n: {
    defaultDropdownText: __('Choose a template'),
  },
};
</script>
<template>
  <gl-collapsible-listbox
    id="service-desk-template-select"
    ref="listbox"
    :items="items"
    :selected="selectedValue"
    :toggle-text="selectedTemplate || $options.i18n.defaultDropdownText"
    :header-text="$options.i18n.defaultDropdownText"
    :reset-button-label="__('Clear')"
    searchable
    block
    class="service-desk-template-select"
    toggle-class="gl-m-0"
    @search="onSearch"
    @select="onSelect"
    @reset="onReset"
  />
</template>
