import EnableWithCreditsModal from './enable_with_credits_modal.vue';

export default {
  component: EnableWithCreditsModal,
  title: 'ee/dependency_firewall/entry/components/enable_with_credits_modal',
};

// `static` keeps the dialog inside the story root, where the accessibility test looks.
// The wrapper's height lets axe see the dialog's text as on screen, so it checks its contrast,
// and `no-fade` keeps that check from running while the dialog fades in.
const Template = (args, { argTypes }) => ({
  components: { EnableWithCreditsModal },
  props: Object.keys(argTypes),
  template:
    '<div class="gl-min-h-screen"><enable-with-credits-modal v-bind="$props" static no-fade /></div>',
});

export const Default = Template.bind({});
Default.args = {
  visible: true,
};
