import { ACTIONS, ACTION_ASK_USER } from 'ee/policy_store/catalog/actions';
import { hiddenCatalogIds } from 'ee/policy_store/catalog/hidden';
import { RULES, RULE_AI_TOOL_CALL_CONTROL } from 'ee/policy_store/catalog/rules';
import { TRIGGERS, TRIGGER_AI_AGENT_TOOL_CALL_REQUESTED } from 'ee/policy_store/catalog/triggers';

const CATALOGS = { triggers: TRIGGERS, rules: RULES, actions: ACTIONS };

describe('hiddenCatalogIds', () => {
  it('names a picker for every catalog, so adding an id is editing a line', () => {
    expect(Object.keys(hiddenCatalogIds({ toolCallPolicies: false })).sort()).toEqual(
      Object.keys(CATALOGS).sort(),
    );
  });

  // Hiding is by id, so an id that names nothing hides nothing: either it is a typo, or the
  // entry was renamed and is being offered again under its new id.
  it.each(Object.keys(CATALOGS))('hides only ids the %s catalog still has', (name) => {
    const known = CATALOGS[name].map(({ id }) => id);

    expect(known).toEqual(
      expect.arrayContaining(hiddenCatalogIds({ toolCallPolicies: false })[name]),
    );
  });

  describe.each`
    toolCallPolicies | expectation
    ${false}         | ${'hides'}
    ${true}          | ${'offers'}
  `('with toolCallPolicies $toolCallPolicies', ({ toolCallPolicies, expectation }) => {
    it.each`
      name          | id
      ${'triggers'} | ${TRIGGER_AI_AGENT_TOOL_CALL_REQUESTED}
      ${'rules'}    | ${RULE_AI_TOOL_CALL_CONTROL}
      ${'actions'}  | ${ACTION_ASK_USER}
    `(`${expectation} $id`, ({ name, id }) => {
      expect(hiddenCatalogIds({ toolCallPolicies })[name].includes(id)).toBe(!toolCallPolicies);
    });
  });

  it('ignores window.gon, so the caller is the only source of the flag', () => {
    window.gon = { features: { aiAgentToolCallPolicies: true } };

    expect(
      hiddenCatalogIds({ toolCallPolicies: false }).triggers.includes(
        TRIGGER_AI_AGENT_TOOL_CALL_REQUESTED,
      ),
    ).toBe(true);
  });
});
