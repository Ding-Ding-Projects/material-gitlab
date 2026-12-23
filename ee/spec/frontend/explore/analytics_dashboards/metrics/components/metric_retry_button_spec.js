import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import MetricRetryButton from 'ee/explore/analytics_dashboards/metrics/components/metric_retry_button.vue';

describe('MetricRetryButton', () => {
  let wrapper;

  const findButton = () => wrapper.findComponent(GlButton);

  const createComponent = (metricLabel = 'Lead time') => {
    wrapper = shallowMountExtended(MetricRetryButton, {
      propsData: { metricLabel },
    });
  };

  describe('default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a link-style button', () => {
      expect(findButton().props('variant')).toBe('link');
      expect(findButton().text()).toBe('Retry');
    });

    it('names the metric in its accessible label', () => {
      expect(findButton().attributes('aria-label')).toBe('Retry loading Lead time');
    });

    describe('when clicked', () => {
      beforeEach(() => {
        findButton().vm.$emit('click');
      });

      it('emits `retry`', () => {
        expect(wrapper.emitted('retry')).toHaveLength(1);
      });
    });
  });

  describe('when the metric name has HTML special characters', () => {
    beforeEach(() => {
      createComponent("Taux d'échec & délai");
    });

    it('does not HTML-escape them in its accessible label', () => {
      expect(findButton().attributes('aria-label')).toBe("Retry loading Taux d'échec & délai");
    });
  });
});
