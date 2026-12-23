import createMockApollo from 'helpers/mock_apollo_helper';
import enableMutation from '../graphql/mutations/dependency_firewall_enable.mutation.graphql';
import entryQuery from '../graphql/queries/dependency_firewall_entry.query.graphql';
import EntryApp from './entry_app.vue';

export default {
  component: EntryApp,
  title: 'ee/dependency_firewall/entry/components/entry_app',
};

const permissionResponse = (enableDependencyFirewall) => ({
  data: {
    group: {
      __typename: 'Group',
      id: 'gid://gitlab/Group/1',
      userPermissions: { __typename: 'GroupPermissions', enableDependencyFirewall },
    },
  },
});

const createTemplate = (enableDependencyFirewall) => () => ({
  components: { EntryApp },
  apolloProvider: createMockApollo([
    [entryQuery, () => Promise.resolve(permissionResponse(enableDependencyFirewall))],
    // Never settles, so the enabling state stays on screen after confirming.
    [enableMutation, () => new Promise(() => {})],
  ]),
  template: '<entry-app full-path="my-group" />',
});

export const CanEnable = {
  render: createTemplate(true),
};

export const CannotEnable = {
  render: createTemplate(false),
};
