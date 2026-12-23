import { GlCollapsibleListbox, GlListboxItem } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import TimezoneDropdown from 'ee/security_orchestration/vendor/timezone_dropdown/timezone_dropdown.vue';

// Cases the copied CE spec does not cover; kept apart so that spec stays diffable against CE.
describe('Vendored TimezoneDropdown edge cases', () => {
  let wrapper;

  const createComponent = (propsData = {}) => {
    wrapper = mountExtended(TimezoneDropdown, {
      propsData: {
        value: '',
        timezoneData: [],
        name: 'user[timezone]',
        ...propsData,
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlCollapsibleListbox);
  const findAllDropdownItems = () => wrapper.findAllComponents(GlListboxItem);
  const findHiddenInput = () => wrapper.find('input');

  describe('with an empty timezone list', () => {
    describe('and no value', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the dropdown with no options and the placeholder label', () => {
        expect(findDropdown().props('items')).toEqual([]);
        expect(findAllDropdownItems()).toHaveLength(0);
        expect(findDropdown().props('toggleText')).toBe('Select timezone');
      });
    });

    describe('and a saved value', () => {
      beforeEach(() => {
        createComponent({ value: 'Asia/Tokyo' });
      });

      it('shows the saved value and keeps it in the hidden input', () => {
        expect(findAllDropdownItems()).toHaveLength(0);
        expect(findDropdown().props('toggleText')).toBe('Asia/Tokyo');
        expect(findHiddenInput().element.value).toBe('Asia/Tokyo');
      });
    });
  });

  describe('with markup in timezone names #security', () => {
    const markupTimezone = {
      identifier: 'Etc/Markup',
      name: '<img src=x onerror=alert(1)>',
      abbr: 'MRK',
      offset: 0,
      formatted_offset: '+00:00',
    };

    beforeEach(() => {
      createComponent({ timezoneData: [markupTimezone] });
    });

    it('renders the name as text, not HTML', () => {
      expect(wrapper.find('img').exists()).toBe(false);
      expect(findAllDropdownItems().at(0).text()).toBe('[UTC 0] <img src=x onerror=alert(1)>');
    });
  });
});
