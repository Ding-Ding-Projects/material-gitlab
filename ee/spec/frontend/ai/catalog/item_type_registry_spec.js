import { showDisableActionItem } from 'ee/ai/catalog/capabilities';
import {
  AI_CATALOG_TYPE_AGENT,
  AI_CATALOG_TYPE_FLOW,
  AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
  AI_CATALOG_TYPE_FOUNDATIONAL_AGENT,
  AI_CATALOG_TYPE_SKILL,
} from 'ee/ai/catalog/constants';
import {
  itemTypeValidator,
  getRegistryItem,
  getRegistryTypes,
} from 'ee/ai/catalog/item_type_registry';

describe('item_type_registry', () => {
  it.each`
    type                                  | label
    ${AI_CATALOG_TYPE_AGENT}              | ${'agents'}
    ${AI_CATALOG_TYPE_FLOW}               | ${'flows'}
    ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW}   | ${'third-party flows'}
    ${AI_CATALOG_TYPE_FOUNDATIONAL_AGENT} | ${'foundational agents'}
    ${AI_CATALOG_TYPE_SKILL}              | ${'skills'}
  `('validates and resolves $label', ({ type }) => {
    expect(itemTypeValidator(type)).toBe(true);
    expect(getRegistryItem(type)).toBeDefined();
  });

  it('rejects an unknown item type from the validator', () => {
    expect(itemTypeValidator('UNKNOWN')).toBe(false);
  });

  it('throws for an unknown item type', () => {
    expect(() => getRegistryItem('UNKNOWN')).toThrow('Unknown AI catalog item type: UNKNOWN');
  });

  it.each`
    type                                  | label                    | publicDescription
    ${AI_CATALOG_TYPE_AGENT}              | ${'agents'}              | ${'Anyone can view and use the agent.'}
    ${AI_CATALOG_TYPE_FLOW}               | ${'flows'}               | ${'Anyone can view and use the flow.'}
    ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW}   | ${'third-party flows'}   | ${'Anyone can view and use the agent.'}
    ${AI_CATALOG_TYPE_FOUNDATIONAL_AGENT} | ${'foundational agents'} | ${'Anyone can view and use the agent.'}
    ${AI_CATALOG_TYPE_SKILL}              | ${'skills'}              | ${'Anyone can view and use the skill.'}
  `(
    'uses the correct $label wording for the public visibility level',
    ({ type, publicDescription }) => {
      expect(getRegistryItem(type).visibilityDescriptions.PUBLIC).toBe(publicDescription);
    },
  );

  // AiCatalogListItem reads visibility tooltips straight off the registry, so every
  // type has to describe all visibility levels.
  it.each(getRegistryTypes())('describes every visibility level for %s', (type) => {
    expect(getRegistryItem(type).visibilityDescriptions).toEqual({
      PUBLIC: expect.any(String),
      RESTRICTED: expect.any(String),
      PRIVATE: expect.any(String),
    });
  });

  it.each`
    type                                | label
    ${AI_CATALOG_TYPE_AGENT}            | ${'agents'}
    ${AI_CATALOG_TYPE_FLOW}             | ${'flows'}
    ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW} | ${'third-party flows'}
  `('uses showDisableActionItem for $label index showActionItem', ({ type }) => {
    expect(getRegistryItem(type).index.showActionItem).toBe(showDisableActionItem);
  });
});
