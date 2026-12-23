import { merge } from 'lodash-es';
import { resolvers } from './resolvers';
import { membersResolvers } from './member_access/resolvers';
import { memberActionResolvers } from './member_access/action_resolvers';

// Merged by key: a spread would keep only the last `Mutation` map.
export const claudePageResolvers = merge({}, resolvers, membersResolvers, memberActionResolvers);
