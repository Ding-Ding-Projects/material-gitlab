import { markRaw } from 'vue';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createApolloProvider from './apollo';
import PolicyStoreContainer from './components/policy_store_container.vue';

/**
 * The six inputs an entry gets at mount (ADR 006 mount contract).
 *
 * @typedef {Object} MountProps
 * @property {Object} context - `{ resources, basePath }`: `resources` are `{ id, fullPath }`
 *   with GIDs, outermost first; `basePath` is the policy store list URL of the container.
 * @property {Object} clients - `{ graphql }`: the host's Apollo client.
 * @property {Object} props - The entry's page facts, such as paths and abilities.
 * @property {Object} features - Flags by YAML definition name, evaluated by the host.
 * @property {Object} preferences - `{ locale, theme }`.
 * @property {Object} services - `{ reportError(error, context?), track(event, data?) }`.
 */

/**
 * Mounts a policy store entry app inside the container.
 *
 * @param {HTMLElement} el - The mount element.
 * @param {MountProps} mountProps
 * @param {Object} entry
 * @param {string} entry.name - The name of the app root.
 * @param {Object} entry.component - The entry app.
 * @returns {Object|null} The root instance, or `null` without an element.
 */
export const mountPolicyStoreEntry = (el, mountProps, { name, component }) => {
  if (!el) return null;

  const { context, clients, props, features, services } = mountProps;

  return initVueApp({
    el,
    name,
    apolloProvider: createApolloProvider(clients.graphql),
    provide: { features, services },
    component: PolicyStoreContainer,
    props: { context, entryProps: props, entry: markRaw(component) },
  });
};
