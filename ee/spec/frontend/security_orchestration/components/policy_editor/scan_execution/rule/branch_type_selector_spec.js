import { GlCollapsibleListbox, GlFormInput } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import BranchTypeSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/rule/branch_type_selector.vue';
import {
  SPECIFIC_BRANCHES,
  SCAN_EXECUTION_BRANCH_TYPE_OPTIONS,
  VALID_SCAN_EXECUTION_BRANCH_TYPE_OPTIONS,
} from 'ee/security_orchestration/components/policy_editor/constants';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';

describe('BranchTypeSelector', () => {
  let wrapper;

  const branchTypesFor =
    (namespaceType) =>
    (options = {}) =>
      SCAN_EXECUTION_BRANCH_TYPE_OPTIONS({ ...options, namespaceType });

  const createComponent = ({ propsData = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(BranchTypeSelector, {
      propsData,
      provide,
    });
  };

  const findBranchTypeListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findBranchesInput = () => wrapper.findComponent(GlFormInput);

  it('should render specific branches by default', () => {
    createComponent();

    expect(findBranchTypeListbox().props('selected')).toBe(SPECIFIC_BRANCHES.value);
    expect(findBranchesInput().exists()).toBe(true);
  });

  describe('branch type options', () => {
    it.each([NAMESPACE_TYPES.GROUP, NAMESPACE_TYPES.PROJECT])(
      'renders the provided %s branch types without a branchTypes prop',
      (namespaceType) => {
        createComponent({
          provide: { scanExecutionBranchTypes: branchTypesFor(namespaceType) },
        });

        expect(findBranchTypeListbox().props('items')).toEqual(
          SCAN_EXECUTION_BRANCH_TYPE_OPTIONS({ namespaceType }),
        );
      },
    );

    it('ignores a provided namespaceType', () => {
      createComponent({
        provide: { namespaceType: NAMESPACE_TYPES.PROJECT },
      });

      expect(findBranchTypeListbox().props('items')).toEqual(
        SCAN_EXECUTION_BRANCH_TYPE_OPTIONS({}),
      );
    });

    it('renders the group branch types by default', () => {
      createComponent();

      expect(findBranchTypeListbox().props('items')).toEqual(
        SCAN_EXECUTION_BRANCH_TYPE_OPTIONS({ namespaceType: NAMESPACE_TYPES.GROUP }),
      );
    });

    it('renders the passed branch types over the provided ones', () => {
      const branchTypes = SCAN_EXECUTION_BRANCH_TYPE_OPTIONS({
        namespaceType: NAMESPACE_TYPES.PROJECT,
        includeTargetTypes: true,
      });

      createComponent({
        propsData: { branchTypes },
        provide: { scanExecutionBranchTypes: branchTypesFor(NAMESPACE_TYPES.GROUP) },
      });

      expect(findBranchTypeListbox().props('items')).toEqual(branchTypes);
    });
  });

  it.each(VALID_SCAN_EXECUTION_BRANCH_TYPE_OPTIONS)(
    'should render different branch types',
    (selectedBranchType) => {
      createComponent({
        propsData: {
          selectedBranchType,
        },
      });

      expect(findBranchTypeListbox().props('selected')).toBe(selectedBranchType);
      expect(findBranchesInput().exists()).toBe(false);
    },
  );

  it.each(VALID_SCAN_EXECUTION_BRANCH_TYPE_OPTIONS)(
    'should change branch type',
    (selectedBranchType) => {
      createComponent();

      findBranchTypeListbox().vm.$emit('select', selectedBranchType);

      expect(wrapper.emitted('set-branch-type')).toEqual([[selectedBranchType]]);
    },
  );

  it('should change branches', () => {
    createComponent();

    findBranchesInput().vm.$emit('input', 'main, release');

    expect(wrapper.emitted('input')).toEqual([[['main', 'release']]]);
  });
});
