import { createWrapper } from '@vue/test-utils';
import { initDependencyFirewallEntry } from 'ee/dependency_firewall/entry';
import EntryApp from 'ee/dependency_firewall/entry/components/entry_app.vue';

// The real app asks GraphQL for the user's permission as soon as it mounts.
jest.mock('ee/dependency_firewall/entry/components/entry_app.vue', () => ({
  name: 'DependencyFirewallEntryApp',
  props: ['fullPath'],
  render(h) {
    return h('div');
  },
}));

describe('initDependencyFirewallEntry', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  describe('without a mount element', () => {
    it('returns null', () => {
      expect(initDependencyFirewallEntry(null)).toBe(null);
    });
  });

  describe('with a mount element', () => {
    let wrapper;

    beforeEach(() => {
      const el = document.createElement('div');
      el.dataset.fullPath = 'my-group';
      document.body.appendChild(el);

      wrapper = createWrapper(initDependencyFirewallEntry(el));
    });

    it('mounts the entry app', () => {
      expect(wrapper.findComponent(EntryApp).exists()).toBe(true);
    });

    it('passes the group path to the app', () => {
      expect(wrapper.findComponent(EntryApp).props('fullPath')).toBe('my-group');
    });
  });
});
