import { claudePageResolvers } from 'ee/ai/integrations/graphql/client_resolvers';
import { resolvers } from 'ee/ai/integrations/graphql/resolvers';
import { membersResolvers } from 'ee/ai/integrations/graphql/member_access/resolvers';
import { memberActionResolvers } from 'ee/ai/integrations/graphql/member_access/action_resolvers';

describe('Claude page resolvers', () => {
  it('answers every query and mutation of the three maps', () => {
    expect(claudePageResolvers).toEqual({
      Query: { ...resolvers.Query, ...membersResolvers.Query },
      Mutation: { ...resolvers.Mutation, ...memberActionResolvers.Mutation },
    });
  });

  it('keeps the integration mutation next to the member mutations', () => {
    expect(Object.keys(claudePageResolvers.Mutation)).toEqual(
      expect.arrayContaining([
        'claudeIntegrationEnable',
        'claudeMembersDisable',
        'claudeMembersEnable',
      ]),
    );
  });

  it('leaves the maps it was built from as they were', () => {
    expect(Object.keys(resolvers.Query)).toEqual(['claudeIntegration']);
    expect(Object.keys(resolvers.Mutation)).not.toContain('claudeMembersDisable');
  });
});
