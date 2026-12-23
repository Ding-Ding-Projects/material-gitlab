import { GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NoteSessionBar from 'ee/ai/shared/widgets/note_session_bar.vue';
import { eventHub, SHOW_SESSION } from 'ee/ai/events/panel';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { getAgentStatusBorderClass } from 'ee/ai/duo_agents_platform/utils';

describe('NoteSessionBar component', () => {
  let wrapper;

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(NoteSessionBar, {
      propsData: {
        sessionId: 'gid://gitlab/DuoWorkflow/42',
        ...props,
      },
      stubs: { GlSprintf },
    });
  };

  const findBar = () => wrapper.findByTestId('note-session-bar');
  const findCause = () => wrapper.findByTestId('note-session-bar-cause');
  const findViewSession = () => wrapper.findComponentByTestId('note-session-bar-view-session');
  const findStatusIcon = () => wrapper.findComponentByTestId('note-session-bar-status-icon');
  const findAnimatedText = () => wrapper.findComponentByTestId('note-session-bar-animated-text');
  const findText = () => wrapper.findByTestId('note-session-bar-text');

  describe.each([null, 'finished', 'idle'])('when status is %s', (status) => {
    beforeEach(() => createComponent({ status }));

    it('does not render the bar', () => {
      expect(findBar().exists()).toBe(false);
    });
  });

  describe('when the bar is visible', () => {
    beforeEach(() => createComponent({ status: 'created' }));

    it('renders a "View session" link button with the session id in its aria-label', () => {
      expect(findViewSession().props('variant')).toBe('link');
      expect(findViewSession().text()).toBe('View session');
      expect(findViewSession().attributes('aria-label')).toBe('View session #42');
    });

    it('does not make the bar itself clickable', () => {
      expect(findBar().element.tagName).toBe('DIV');
    });
  });

  const findMarginClasses = () =>
    findBar()
      .classes()
      .filter((c) => /^gl-m[trblxy]?-/.test(c));

  describe.each`
    status       | expectedProps
    ${'created'} | ${{ name: 'GitLab Duo', messages: ['%{name} is getting started'] }}
    ${'running'} | ${{ name: 'GitLab Duo', messages: [], autorotate: true }}
  `('when status is $status', ({ status, expectedProps }) => {
    beforeEach(() => createComponent({ status }));

    it('leaves announcing the text to DuoAnimatedLoadingText', () => {
      expect(findBar().find('[role="status"]').exists()).toBe(false);
    });

    it('renders DuoAnimatedLoadingText with the matching messages', () => {
      expect(findAnimatedText().props()).toMatchObject(expectedProps);
    });

    it('does not show a status icon', () => {
      expect(findStatusIcon().exists()).toBe(false);
    });

    it('centers the animated text with the "View session" link', () => {
      expect(findAnimatedText().classes()).toContain('gl-flex');
      expect(findAnimatedText().element.parentElement.classList).toContain('gl-items-center');
    });

    it('lets "View session" wrap onto its own line', () => {
      expect(findAnimatedText().element.parentElement.classList).toContain('gl-flex-wrap');
    });

    it('renders the bar without a border or padding', () => {
      expect(findBar().classes()).not.toContain('gl-border-l');
      expect(findBar().classes()).not.toContain('gl-pl-3');
    });

    it('leaves outer spacing to the parent', () => {
      expect(findMarginClasses()).toEqual([]);
    });
  });

  describe.each`
    status                           | icon                  | variant      | phrase
    ${'paused'}                      | ${'status-paused'}    | ${'subtle'}  | ${'GitLab Duo session is paused'}
    ${'input_required'}              | ${'status-alert'}     | ${'warning'} | ${'GitLab Duo needs input'}
    ${'plan_approval_required'}      | ${'status-alert'}     | ${'warning'} | ${'GitLab Duo needs input'}
    ${'tool_call_approval_required'} | ${'status-alert'}     | ${'warning'} | ${'GitLab Duo needs input'}
    ${'failed'}                      | ${'status-failed'}    | ${'danger'}  | ${'GitLab Duo failed'}
    ${'stopped'}                     | ${'status-cancelled'} | ${'subtle'}  | ${'GitLab Duo session was canceled'}
  `('when status is $status', ({ status, icon, variant, phrase }) => {
    beforeEach(() => createComponent({ status }));

    it(`shows the ${icon} icon with the ${variant} variant`, () => {
      expect(findStatusIcon().props()).toMatchObject({ name: icon, variant, size: 12 });
    });

    it('does not render DuoAnimatedLoadingText', () => {
      expect(findAnimatedText().exists()).toBe(false);
    });

    it('announces the status phrase, without the View session link, to screen readers', () => {
      expect(findText().attributes('role')).toBe('status');
      expect(findViewSession().element.closest('[role="status"]')).toBe(null);
    });

    it('renders GitLab Duo in bold within the status phrase', () => {
      expect(findText().find('strong').text()).toBe('GitLab Duo');
      expect(findText().text()).toBe(phrase);
    });

    it('renders a left border in the status color, padded inside the border', () => {
      expect(findBar().classes()).toEqual(
        expect.arrayContaining([
          'gl-border-l',
          'gl-pl-3',
          getAgentStatusBorderClass(status.toUpperCase()),
        ]),
      );
    });

    it('leaves outer spacing to the parent', () => {
      expect(findMarginClasses()).toEqual([]);
    });
  });

  describe('when status is failed', () => {
    describe('with a failure cause', () => {
      beforeEach(() => createComponent({ status: 'failed', failureCause: 'Rate limit reached' }));

      it('renders the cause after the status phrase', () => {
        expect(findText().text().replace(/\s+/g, ' ')).toBe(
          'GitLab Duo failed · Rate limit reached',
        );
        expect(findCause().text()).toBe('Rate limit reached');
      });

      it('leaves the separator readable so screen readers pause before the cause', () => {
        expect(findText().find('[aria-hidden]').exists()).toBe(false);
      });

      it('renders the View session link after the cause', () => {
        expect(findViewSession().exists()).toBe(true);
      });
    });

    describe.each([null, '', '   '])('with failure cause %j', (failureCause) => {
      beforeEach(() => createComponent({ status: 'failed', failureCause }));

      it('omits the cause', () => {
        expect(findCause().exists()).toBe(false);
        expect(findText().text()).toBe('GitLab Duo failed');
      });
    });
  });

  describe.each(['created', 'running', 'failed'])(
    'when "View session" is clicked with status %s',
    (status) => {
      beforeEach(() => {
        createComponent({ status });
        jest.spyOn(eventHub, '$emit');
        findViewSession().vm.$emit('click');
      });

      it('emits SHOW_SESSION with the numeric session id', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith(SHOW_SESSION, { id: 42 });
      });

      it('tracks the click with the session status', () => {
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_view_session_link_in_note_session_bar',
          { label: status },
          undefined,
        );
      });
    },
  );
});
