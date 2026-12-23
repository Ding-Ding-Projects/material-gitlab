import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { makeMockUserGroupCalloutDismisser } from 'helpers/mock_user_group_callout_dismisser';
import { mockTracking, unmockTracking } from 'helpers/tracking_helper';
import { stubExperiments } from 'helpers/experimentation_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { TRACKING_CONTEXT_SCHEMA } from '~/experimentation/constants';
import UserGroupCalloutDismisser from '~/vue_shared/components/user_group_callout_dismisser.vue';
import ReTrialCard from 'ee/groups/billing/components/components_with_dap_monthly_commit/re_trial_card.vue';

describe('ReTrialCard', () => {
  let wrapper;
  let dismissSpy;

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  const defaultProvide = {
    eligibleForRetrial: true,
    canStartTrial: true,
    trialActive: false,
    retrialCardDismissed: false,
    retrialCardFeatureName: 'billing_retrial_card',
    groupId: 7,
    startTrialPath: '/-/trials/new?namespace_id=7',
  };

  const createComponent = ({ provide = {}, shouldShowCallout = true } = {}) => {
    dismissSpy = jest.fn();

    wrapper = shallowMountExtended(ReTrialCard, {
      provide: {
        ...defaultProvide,
        ...provide,
      },
      stubs: {
        UserGroupCalloutDismisser: makeMockUserGroupCalloutDismisser({
          dismiss: dismissSpy,
          shouldShowCallout,
        }),
      },
    });
  };

  const findCard = () => wrapper.findByTestId('re-trial-card');
  const findCta = () => wrapper.findComponentByTestId('re-trial-card-cta');
  const findDismissButton = () => wrapper.findComponentByTestId('re-trial-card-dismiss');
  const findDismisser = () => wrapper.findComponent(UserGroupCalloutDismisser);
  const findTrackEventSpy = () => bindInternalEventDocument(wrapper.element).trackEventSpy;

  describe('when the namespace is re-trial eligible', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the card', () => {
      expect(findCard().exists()).toBe(true);
    });

    it('passes the callout name and group to the dismisser', () => {
      expect(findDismisser().props()).toMatchObject({
        featureName: 'billing_retrial_card',
        groupId: 7,
        skipQuery: true,
      });
    });

    it('renders the heading and value statement', () => {
      expect(wrapper.text()).toContain('Start a GitLab Ultimate trial');
      expect(wrapper.text()).toContain(
        'Try everything GitLab Ultimate offers for your group. Free for 30 days, no credit card required.',
      );
    });

    it('renders the three benefits', () => {
      expect(wrapper.text()).toContain('Advanced security & compliance');
      expect(wrapper.text()).toContain('GitLab Duo Agent Platform');
      expect(wrapper.text()).toContain('Higher compute & seat limits');
    });

    it('points the CTA at the trial flow for the namespace', () => {
      expect(findCta().attributes('href')).toBe('/-/trials/new?namespace_id=7');
    });

    it('renders a labelled dismiss button', () => {
      expect(findDismissButton().attributes('aria-label')).toBe('Dismiss');
    });
  });

  describe.each`
    source            | tag
    ${'billing_page'} | ${'H3'}
    ${'group_page'}   | ${'H2'}
  `('with source $source', ({ source, tag }) => {
    beforeEach(() => {
      createComponent({ provide: { source } });
    });

    it(`renders the heading as an ${tag.toLowerCase()}`, () => {
      const heading = wrapper.find('h2, h3');

      expect(heading.element.tagName).toBe(tag);
      expect(heading.text()).toBe('Start a GitLab Ultimate trial');
    });
  });

  describe.each`
    reason                              | provide
    ${'not re-trial eligible'}          | ${{ eligibleForRetrial: false }}
    ${'the user cannot start a trial'}  | ${{ canStartTrial: false }}
    ${'a trial is already active'}      | ${{ trialActive: true }}
    ${'the card was already dismissed'} | ${{ retrialCardDismissed: true }}
  `('when $reason', ({ provide }) => {
    beforeEach(() => {
      createComponent({ provide });
    });

    it('renders nothing', () => {
      expect(findDismisser().exists()).toBe(false);
      expect(findCard().exists()).toBe(false);
    });
  });

  describe('when the callout was dismissed in this session', () => {
    beforeEach(() => {
      createComponent({ shouldShowCallout: false });
    });

    it('does not render the card', () => {
      expect(findCard().exists()).toBe(false);
    });
  });

  describe('when the dismiss button is clicked', () => {
    beforeEach(() => {
      createComponent();

      findDismissButton().vm.$emit('click');
    });

    it('dismisses the callout', () => {
      expect(dismissSpy).toHaveBeenCalled();
    });
  });

  describe('GLEX tracking', () => {
    let trackingSpy;

    afterEach(() => {
      unmockTracking();
    });

    describe('when the experiment is not published', () => {
      beforeEach(() => {
        window.gl = window.gl || {};
        window.gl.experiments = {};
        trackingSpy = mockTracking(undefined, undefined, jest.spyOn);
        createComponent();
      });

      it('does not track render_retrial_card on mount', () => {
        expect(trackingSpy).not.toHaveBeenCalledWith(
          expect.anything(),
          'render_retrial_card',
          expect.anything(),
        );
      });

      it('does not track click_retrial_card on CTA click', () => {
        findCta().vm.$emit('click');

        expect(trackingSpy).not.toHaveBeenCalledWith(
          expect.anything(),
          'click_retrial_card',
          expect.anything(),
        );
      });

      it('does not track dismiss_retrial_card on dismiss', () => {
        findDismissButton().vm.$emit('click');

        expect(trackingSpy).not.toHaveBeenCalledWith(
          expect.anything(),
          'dismiss_retrial_card',
          expect.anything(),
        );
      });
    });

    describe('when the experiment is published', () => {
      beforeEach(() => {
        stubExperiments({ group_page_retrial_card: 'candidate' });
        trackingSpy = mockTracking(undefined, undefined, jest.spyOn);
      });

      describe.each(['group_page', 'billing_page'])('with source %s', (source) => {
        beforeEach(() => {
          createComponent({ provide: { source } });
        });

        it('tracks render_retrial_card with the experiment context on mount', () => {
          expect(trackingSpy).toHaveBeenCalledWith(
            'group_page_retrial_card',
            'render_retrial_card',
            expect.objectContaining({
              label: source,
              context: {
                schema: TRACKING_CONTEXT_SCHEMA,
                data: expect.objectContaining({
                  experiment: 'group_page_retrial_card',
                  variant: 'candidate',
                }),
              },
            }),
          );
        });
      });

      describe('when the card is hidden because a trial is active', () => {
        beforeEach(() => {
          createComponent({ provide: { source: 'billing_page', trialActive: true } });
        });

        it('does not track render_retrial_card on mount', () => {
          expect(trackingSpy).not.toHaveBeenCalledWith(
            expect.anything(),
            'render_retrial_card',
            expect.anything(),
          );
        });
      });
    });
  });

  describe('existing Billing internal events', () => {
    describe('when source is billing_page (default)', () => {
      beforeEach(() => {
        stubExperiments({ group_page_retrial_card: 'candidate' });
        createComponent();
      });

      it('fires click_start_trial_on_retrial_card_group_billing on CTA click', () => {
        const trackEventSpy = findTrackEventSpy();
        findCta().vm.$emit('click');

        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_start_trial_on_retrial_card_group_billing',
          {},
          undefined,
        );
      });

      it('fires dismiss_retrial_card_group_billing on dismiss', () => {
        const trackEventSpy = findTrackEventSpy();
        findDismissButton().vm.$emit('click');

        expect(trackEventSpy).toHaveBeenCalledWith(
          'dismiss_retrial_card_group_billing',
          {},
          undefined,
        );
      });
    });

    describe('when source is group_page', () => {
      beforeEach(() => {
        stubExperiments({ group_page_retrial_card: 'candidate' });
        createComponent({ provide: { source: 'group_page' } });
      });

      it('does not fire click_start_trial_on_retrial_card_group_billing on CTA click', () => {
        const trackEventSpy = findTrackEventSpy();
        findCta().vm.$emit('click');

        expect(trackEventSpy.mock.calls.map(([event]) => event)).not.toContain(
          'click_start_trial_on_retrial_card_group_billing',
        );
      });

      it('does not fire dismiss_retrial_card_group_billing on dismiss', () => {
        const trackEventSpy = findTrackEventSpy();
        findDismissButton().vm.$emit('click');

        expect(trackEventSpy.mock.calls.map(([event]) => event)).not.toContain(
          'dismiss_retrial_card_group_billing',
        );
      });
    });
  });
});
