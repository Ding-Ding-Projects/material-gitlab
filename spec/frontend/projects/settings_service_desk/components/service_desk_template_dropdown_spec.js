import { GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { stubComponent } from 'helpers/stub_component';
import ServiceDeskTemplateDropdown from '~/projects/settings_service_desk/components/service_desk_template_dropdown.vue';
import { TEMPLATES } from './mock_data';

describe('ServiceDeskTemplateDropdown', () => {
  let wrapper;
  let closeAndFocus;

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findOption = (groupIndex, optionIndex) =>
    findListbox().props('items')[groupIndex].options[optionIndex];

  const createComponent = (props = {}) => {
    closeAndFocus = jest.fn();
    wrapper = shallowMount(ServiceDeskTemplateDropdown, {
      propsData: {
        templates: TEMPLATES,
        ...props,
      },
      stubs: {
        GlCollapsibleListbox: stubComponent(GlCollapsibleListbox, { methods: { closeAndFocus } }),
      },
    });
  };

  describe('when no template is selected', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders "Choose a template"', () => {
      expect(findListbox().props()).toMatchObject({
        toggleText: 'Choose a template',
        headerText: 'Choose a template',
        selected: null,
        searchable: true,
      });
    });
  });

  it('groups the templates by their section', () => {
    createComponent();

    expect(findListbox().props('items')).toMatchObject([
      {
        text: 'Project #1',
        options: [{ text: 'Bug' }, { text: 'Documentation' }, { text: 'Security release' }],
      },
      { text: 'Project #2', options: [{ text: 'Bug' }] },
    ]);
  });

  it('selects the template from the selected project', () => {
    createComponent({ selectedTemplate: 'Bug', selectedFileTemplateProjectId: 2 });

    expect(findListbox().props('toggleText')).toBe('Bug');
    expect(findListbox().props('selected')).toBe(findOption(1, 0).value);
  });

  describe('when no project ID is saved', () => {
    beforeEach(() => {
      createComponent({ selectedTemplate: 'Bug', selectedFileTemplateProjectId: null });
    });

    it('selects the first matching template', () => {
      expect(findListbox().props('selected')).toBe(findOption(0, 0).value);
    });
  });

  it('filters the templates by the search term', async () => {
    createComponent();

    await findListbox().vm.$emit('search', ' secu ');

    expect(findListbox().props('items')).toMatchObject([
      { text: 'Project #1', options: [{ text: 'Security release' }] },
    ]);
  });

  describe('when the search term is only spaces', () => {
    let allItems;

    beforeEach(async () => {
      createComponent();
      allItems = findListbox().props('items');

      await findListbox().vm.$emit('search', '   ');
    });

    it('shows every template', () => {
      expect(findListbox().props('items')).toEqual(allItems);
    });
  });

  describe('when a template is selected', () => {
    beforeEach(() => {
      createComponent();

      findListbox().vm.$emit('select', findOption(1, 0).value);
    });

    it('emits the template key and project ID', () => {
      expect(wrapper.emitted('change')).toEqual([
        [{ selectedFileTemplateProjectId: 2, selectedTemplate: 'Bug' }],
      ]);
    });
  });

  it('clears the selection on reset', () => {
    createComponent({ selectedTemplate: 'Bug', selectedFileTemplateProjectId: 1 });

    expect(findListbox().props('resetButtonLabel')).toBe('Clear');

    findListbox().vm.$emit('reset');

    expect(wrapper.emitted('change')).toEqual([
      [{ selectedFileTemplateProjectId: null, selectedTemplate: null }],
    ]);
  });

  it('closes the listbox and moves focus to its toggle on reset', () => {
    createComponent({ selectedTemplate: 'Bug', selectedFileTemplateProjectId: 1 });

    findListbox().vm.$emit('reset');

    expect(closeAndFocus).toHaveBeenCalledTimes(1);
  });

  describe('with one template project in two sections', () => {
    const sharedTemplates = [
      'Group A',
      [{ name: 'Bug', key: 'Bug', project_id: 7 }],
      'Project Templates',
      [{ name: 'Bug', key: 'Bug', project_id: 7 }],
    ];

    beforeEach(() => {
      createComponent({
        templates: sharedTemplates,
        selectedTemplate: 'Bug',
        selectedFileTemplateProjectId: 7,
      });
    });

    it('gives each option its own value', () => {
      expect(findOption(0, 0).value).not.toBe(findOption(1, 0).value);
    });

    it('selects the first matching option', () => {
      expect(findListbox().props('selected')).toBe(findOption(0, 0).value);
    });

    it('emits the template from the option in the second section', () => {
      findListbox().vm.$emit('select', findOption(1, 0).value);

      expect(wrapper.emitted('change')).toEqual([
        [{ selectedFileTemplateProjectId: 7, selectedTemplate: 'Bug' }],
      ]);
    });
  });
});
