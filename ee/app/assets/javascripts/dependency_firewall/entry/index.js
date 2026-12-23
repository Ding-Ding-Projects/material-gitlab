import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import EntryApp from './components/entry_app.vue';

Vue.use(VueApollo);

export const initDependencyFirewallEntry = (el) => {
  if (!el) return null;

  const { fullPath } = el.dataset;

  return initVueApp({
    el,
    name: 'DependencyFirewallEntryRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient() }),
    component: EntryApp,
    props: { fullPath },
  });
};
