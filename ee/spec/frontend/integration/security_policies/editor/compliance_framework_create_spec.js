import { within } from '@testing-library/vue';
import complianceFrameworks from 'test_fixtures/graphql/security_policies/integration/get_compliance_frameworks_for_dropdown.query.graphql.json';
import createdComplianceFrameworks from 'test_fixtures/graphql/security_policies/integration/get_compliance_frameworks_for_dropdown_created.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import {
  findListboxItem,
  findScopeTypeListbox,
  pick,
  previewScope,
} from '../test_support/policy_scope';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

// The values the 'when a compliance framework is created' context of
// ee/spec/frontend/fixtures/security_policies_integration.rb sent, so the recordings match.
const NEW_FRAMEWORK_NAME = 'HIPAA';
const NEW_FRAMEWORK_DESCRIPTION = 'Health data';
const NEW_FRAMEWORK_COLOR = '#1f75cb';

const EXISTING_FRAMEWORKS = complianceFrameworks.data.namespace.complianceFrameworks.nodes;
// Each recording runs its own mutation, so only the rendered list knows the ID shown.
const NEW_FRAMEWORK = createdComplianceFrameworks.data.namespace.complianceFrameworks.nodes.find(
  ({ name }) => name === NEW_FRAMEWORK_NAME,
);

// A hidden BModal can stay in the DOM, so the open dialog is found by its `show` class.
const findOpenModal = () => document.querySelector('#framework-form-modal.show');
const findInOpenModal = (finder) => () => {
  const modal = findOpenModal();
  return modal ? finder(modal) : null;
};

describe('Security policy editor compliance framework creation', () => {
  describe('in a group, scan execution editor scoped to projects with a framework', () => {
    setupBeforeEach(async () => {
      // Every page sets the suggested colours, and the dialog's colour picker renders them.
      window.gon.suggested_label_colors = { [NEW_FRAMEWORK_COLOR]: 'Blue' };
      mountPolicyEditor({ fullPath: GROUP_PATH, policy: null });
      await waitForElement(findScopeTypeListbox);
      await pick('projects_with_framework');
      await waitForElement(() => findListboxItem(EXISTING_FRAMEWORKS[0].id));
    });

    it('creates a framework from the scope and scopes the policy to it', async () => {
      await waitAndClick(() =>
        findButtonContainingText('Create new framework label', document.body),
      );

      const modal = await waitForElement(findOpenModal);
      expect(getText(modal.querySelector('.modal-title'))).toBe('New compliance framework');

      await waitAndSetValue(
        findInOpenModal((el) => within(el).queryByTestId('name-input')),
        NEW_FRAMEWORK_NAME,
      );
      await waitAndSetValue(
        findInOpenModal((el) => within(el).queryByTestId('description-input')),
        NEW_FRAMEWORK_DESCRIPTION,
      );
      await waitAndSetValue(
        findInOpenModal((el) => within(el).queryByPlaceholderText('#RRGGBB')),
        NEW_FRAMEWORK_COLOR,
      );
      await waitAndClick(findInOpenModal((el) => within(el).queryByTestId('submit-btn')));

      await waitForAssertion(() => {
        expect(findOpenModal()).toBe(null);
      });

      const newItem = await waitForElement(() => findListboxItem(NEW_FRAMEWORK.id));
      expect(getText(newItem)).toContain(NEW_FRAMEWORK_NAME);
      EXISTING_FRAMEWORKS.forEach(({ id, name }) => {
        expect(getText(findListboxItem(id))).toContain(name);
      });

      await pick(NEW_FRAMEWORK.id);

      await waitForAssertion(() => {
        expect(previewScope().compliance_frameworks).toEqual([
          { id: getIdFromGraphQLId(NEW_FRAMEWORK.id) },
        ]);
      });
    });
  });
});
