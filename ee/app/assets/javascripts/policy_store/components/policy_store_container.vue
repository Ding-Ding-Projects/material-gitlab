<script>
import { getTypeFromGraphQLId } from '~/graphql_shared/utils';
import { TYPENAME_GROUP, TYPENAME_PROJECT } from '~/graphql_shared/constants';
import {
  NAMESPACE_TYPE_GROUP,
  NAMESPACE_TYPE_ORGANIZATION,
  NAMESPACE_TYPE_PROJECT,
} from '../constants';

const NAMESPACE_TYPES_BY_GID_TYPE = {
  [TYPENAME_GROUP]: NAMESPACE_TYPE_GROUP,
  [TYPENAME_PROJECT]: NAMESPACE_TYPE_PROJECT,
};

// Decides once, before any request, whether the entry reads namespace(fullPath:) or
// organization(id:): a namespace resource wins, an organization id is used only without one.
const resolveContainer = ({ resources = [], basePath = '' }, organizationId) => {
  const innermost = resources.at(-1);

  if (innermost) {
    const namespaceType = NAMESPACE_TYPES_BY_GID_TYPE[getTypeFromGraphQLId(innermost.id)];

    if (namespaceType) {
      return {
        namespaceType,
        namespacePath: innermost.fullPath,
        // A project has no detail page, so its list leaves the rows unlinked.
        listPath: namespaceType === NAMESPACE_TYPE_PROJECT ? '' : basePath,
      };
    }
  }

  if (organizationId) {
    return { namespaceType: NAMESPACE_TYPE_ORGANIZATION, namespacePath: '', listPath: basePath };
  }

  return null;
};

export default {
  name: 'PolicyStoreContainer',
  inject: ['services'],
  provide() {
    return {
      ...this.entryProps,
      ...this.container,
      organizationId: this.entryProps.organizationId ?? '',
    };
  },
  props: {
    context: {
      type: Object,
      required: true,
    },
    entryProps: {
      type: Object,
      required: true,
    },
    entry: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      container: resolveContainer(this.context, this.entryProps.organizationId),
    };
  },
  created() {
    if (!this.container) {
      // eslint-disable-next-line @gitlab/require-i18n-strings
      this.services.reportError(new Error('Policy store mounted without a container'));
    }
  },
};
</script>

<template>
  <component :is="entry" v-if="container" />
</template>
