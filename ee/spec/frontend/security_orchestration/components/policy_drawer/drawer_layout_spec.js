import { GlSprintf, GlLink } from '@gitlab/ui';
import { trimText } from 'helpers/text_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DrawerLayout from 'ee/security_orchestration/components/policy_drawer/drawer_layout.vue';
import {
  DEFAULT_DESCRIPTION_LABEL,
  ENABLED_LABEL,
  NOT_ENABLED_LABEL,
} from 'ee/security_orchestration/components/policy_drawer/constants';
import ScopeInfoRow from 'ee/security_orchestration/components/policy_drawer/scope_info_row.vue';
import {
  mockGroupScanExecutionPolicy,
  mockProjectScanExecutionPolicy,
} from '../../mocks/mock_scan_execution_policy_data';

describe('DrawerLayout component', () => {
  let wrapper;

  const DESCRIPTION = 'This policy enforces pipeline configuration to have a job with DAST scan';
  const TYPE = 'Scan Execution';

  const findCustomDescription = () => wrapper.findByTestId('custom-description-text');
  const findDefaultDescription = () => wrapper.findByTestId('default-description-text');
  const findEnabledText = () => wrapper.findByTestId('enabled-status-text');
  const findNotEnabledText = () => wrapper.findByTestId('not-enabled-status-text');
  const findSourceSection = () => wrapper.findByTestId('policy-source');
  const findScopeInfoRow = () => wrapper.findComponent(ScopeInfoRow);
  const findLink = () => wrapper.findComponent(GlLink);
  const componentStatusText = (status) => (status ? 'does' : 'does not');

  const factory = ({ propsData = {} }) => {
    wrapper = shallowMountExtended(DrawerLayout, {
      propsData: {
        type: TYPE,
        ...propsData,
      },
      scopedSlots: {
        summary: `<span data-testid="summary-text">Summary</span>`,
        additionalDetails: `<span data-testid="additional-details">More</span>`,
      },
      stubs: {
        GlSprintf,
      },
    });
  };

  describe.each`
    context                 | propsData                                                               | enabled  | hasDescription
    ${'enabled policy'}     | ${{ policy: mockProjectScanExecutionPolicy, description: DESCRIPTION }} | ${true}  | ${true}
    ${'not enabled policy'} | ${{ policy: { ...mockProjectScanExecutionPolicy, enabled: false } }}    | ${false} | ${false}
  `('$context', ({ enabled, hasDescription, propsData }) => {
    beforeEach(() => {
      factory({ propsData });
    });

    it.each`
      component                | status                                  | finder                    | exists             | text
      ${'custom description'}  | ${componentStatusText(hasDescription)}  | ${findCustomDescription}  | ${hasDescription}  | ${DESCRIPTION}
      ${'default description'} | ${componentStatusText(!hasDescription)} | ${findDefaultDescription} | ${!hasDescription} | ${DEFAULT_DESCRIPTION_LABEL}
      ${'enabled text'}        | ${componentStatusText(enabled)}         | ${findEnabledText}        | ${enabled}         | ${ENABLED_LABEL}
      ${'not enabled text'}    | ${componentStatusText(!enabled)}        | ${findNotEnabledText}     | ${!enabled}        | ${NOT_ENABLED_LABEL}
    `('$status render the $component', ({ exists, finder, text }) => {
      const component = finder();
      expect(component.exists()).toBe(exists);
      if (exists) {
        expect(component.text()).toBe(text);
      }
    });

    it('matches the snapshots', () => {
      expect(wrapper.element).toMatchSnapshot();
    });
  });

  describe('source field', () => {
    const groupSource = { __typename: 'GroupSecurityPolicySource', inherited: false };

    it.each`
      title                    | policy                                                                   | expectedResult
      ${'project source'}      | ${mockProjectScanExecutionPolicy}                                        | ${'This is a project-level policy'}
      ${'group source'}        | ${{ ...mockProjectScanExecutionPolicy, source: groupSource }}            | ${'This is a group-level policy'}
      ${'instance source'}     | ${{ ...mockProjectScanExecutionPolicy, source: groupSource, csp: true }} | ${'This is an instance policy'}
      ${'source w/o typename'} | ${{ ...mockProjectScanExecutionPolicy, source: { inherited: false } }}   | ${'This is a group-level policy'}
    `(
      'displays the label for a not inherited policy with a $title',
      ({ policy, expectedResult }) => {
        factory({ propsData: { policy } });
        expect(findSourceSection().text()).toBe(expectedResult);
      },
    );

    describe('inherited', () => {
      it('displays correctly for a group-level policy being displayed on a project', () => {
        factory({ propsData: { policy: mockGroupScanExecutionPolicy } });
        expect(trimText(findSourceSection().text())).toBe(
          'This policy is inherited from parent-group-name',
        );
        expect(findLink().text()).toBe('parent-group-name');
        expect(findLink().attributes('href')).toBe(
          'http://test.host/groups/parent-group-path/-/security/policies',
        );
      });

      it('displays correctly for a instance policy', () => {
        factory({
          propsData: { policy: { ...mockGroupScanExecutionPolicy, csp: true } },
        });
        expect(trimText(findSourceSection().text())).toBe(
          'This instance policy is inherited from parent-group-name',
        );
      });
    });
  });

  describe('policy without source namespace', () => {
    it.each`
      typename                         | inherited | expectedResult
      ${'GroupSecurityPolicySource'}   | ${true}   | ${'This policy is inherited'}
      ${'GroupSecurityPolicySource'}   | ${false}  | ${'This is a group-level policy'}
      ${'ProjectSecurityPolicySource'} | ${false}  | ${'This is a project-level policy'}
    `(
      'should not render link for policies without namespace',
      ({ typename, inherited, expectedResult }) => {
        factory({
          propsData: {
            policy: {
              ...mockProjectScanExecutionPolicy,
              source: {
                __typename: typename,
                inherited,
                namespace: undefined,
              },
            },
          },
        });

        expect(findLink().exists()).toBe(false);
        expect(findSourceSection().text()).toBe(expectedResult);
      },
    );
  });

  describe('policy scope', () => {
    it('renders policy scope', () => {
      factory({
        propsData: {
          policy: mockProjectScanExecutionPolicy,
        },
      });

      expect(findScopeInfoRow().exists()).toBe(true);
      expect(findScopeInfoRow().props('isInstanceLevel')).toBe(false);
    });
  });

  describe('when showStatus is false', () => {
    beforeEach(() => {
      factory({ propsData: { policy: mockProjectScanExecutionPolicy, showStatus: false } });
    });

    it('hides enabled text', () => {
      expect(findEnabledText().exists()).toBe(false);
    });
  });

  describe('when showPolicyScope is false', () => {
    beforeEach(() => {
      factory({ propsData: { policy: mockProjectScanExecutionPolicy, showPolicyScope: false } });
    });

    it('hides scope info row component', () => {
      expect(findScopeInfoRow().exists()).toBe(false);
    });
  });
});
