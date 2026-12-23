import createDefaultClient from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { InternalEvents } from '~/tracking';
import { darkModeEnabled } from '~/lib/utils/color_utils';
import initMount, { hostFeatures, hostServices } from 'ee/policy_store/init_mount';

jest.mock('~/lib/graphql');
jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/color_utils');

const PAGE_FACTS = {
  context: {
    resources: [{ id: 'gid://gitlab/Group/11', fullPath: 'flightjs' }],
    basePath: '/groups/flightjs/-/security/policy_store',
  },
  props: { emptyListSvgPath: '/empty.svg', organizationId: 1 },
};

const MOUNT_PROPS_KEYS = ['clients', 'context', 'features', 'preferences', 'props', 'services'];

describe('initMount', () => {
  const client = { cache: {} };
  const mountResult = { root: true };
  let el;
  let mount;

  const createElement = (mountProps = JSON.stringify(PAGE_FACTS)) => {
    el = document.createElement('div');
    if (mountProps !== null) el.dataset.mountProps = mountProps;
    document.body.appendChild(el);
  };

  const mountedWith = () => mount.mock.calls[0][1];

  beforeEach(() => {
    createDefaultClient.mockReturnValue(client);
    darkModeEnabled.mockReturnValue(false);
    mount = jest.fn().mockReturnValue(mountResult);
    window.gon = {};
    document.documentElement.lang = 'en';
  });

  afterEach(() => {
    document.body.innerHTML = '';
    document.documentElement.removeAttribute('lang');
  });

  describe('with an element carrying data-mount-props', () => {
    beforeEach(() => {
      createElement();
    });

    it("returns what the entry's mount returns", () => {
      expect(initMount(el, mount)).toBe(mountResult);
    });

    it('calls mount with the element and the six MountProps keys', () => {
      initMount(el, mount);

      expect(mount).toHaveBeenCalledTimes(1);
      expect(mount.mock.calls[0][0]).toBe(el);
      expect(Object.keys(mountedWith()).sort()).toEqual(MOUNT_PROPS_KEYS);
    });

    it('passes the page facts from the view as context and props', () => {
      initMount(el, mount);

      expect(mountedWith().context).toEqual(PAGE_FACTS.context);
      expect(mountedWith().props).toEqual(PAGE_FACTS.props);
    });

    it('freezes the object and each key', () => {
      initMount(el, mount);

      const mountProps = mountedWith();

      expect(Object.isFrozen(mountProps)).toBe(true);
      MOUNT_PROPS_KEYS.forEach((key) => {
        expect(Object.isFrozen(mountProps[key])).toBe(true);
      });
    });

    it('builds a GraphQL client for the mount', () => {
      initMount(el, mount);

      expect(mountedWith().clients).toEqual({ graphql: client });
    });

    it('fills the preferences from the document', () => {
      document.documentElement.lang = 'fr';
      darkModeEnabled.mockReturnValue(true);

      initMount(el, mount);

      expect(mountedWith().preferences).toEqual({ locale: 'fr', theme: 'dark' });
    });

    it('uses the light theme with dark mode off', () => {
      initMount(el, mount);

      expect(mountedWith().preferences.theme).toBe('light');
    });

    it('fills features and services from the host', () => {
      window.gon = { features: { aiAgentToolCallPolicies: true } };

      initMount(el, mount);

      expect(mountedWith().features).toEqual({ ai_agent_tool_call_policies: true });
      expect(mountedWith().services).toEqual({
        reportError: expect.any(Function),
        track: expect.any(Function),
      });
    });
  });

  describe('without an element', () => {
    it('returns null and mounts nothing', () => {
      expect(initMount(null, mount)).toBeNull();
      expect(mount).not.toHaveBeenCalled();
      expect(createDefaultClient).not.toHaveBeenCalled();
    });
  });

  // EC-2: views always render the attribute; the request specs pin that.
  describe.each`
    description                         | mountProps
    ${'without data-mount-props'}       | ${null}
    ${'with data-mount-props not JSON'} | ${'{not json'}
  `('$description', ({ mountProps }) => {
    beforeEach(() => {
      createElement(mountProps);
    });

    it('throws before mounting', () => {
      expect(() => initMount(el, mount)).toThrow(SyntaxError);
      expect(mount).not.toHaveBeenCalled();
    });
  });
});

describe('hostFeatures', () => {
  it.each`
    description                   | gon                                                 | expected
    ${'the flag pushed as true'}  | ${{ features: { aiAgentToolCallPolicies: true } }}  | ${true}
    ${'the flag pushed as false'} | ${{ features: { aiAgentToolCallPolicies: false } }} | ${false}
    ${'no flag pushed'}           | ${{ features: {} }}                                 | ${false}
    ${'no features in gon'}       | ${{}}                                               | ${false}
  `('maps ai_agent_tool_call_policies to $expected with $description', ({ gon, expected }) => {
    window.gon = gon;

    expect(hostFeatures()).toEqual({ ai_agent_tool_call_policies: expected });
  });
});

describe('hostServices', () => {
  it('forwards reportError with both arguments to the Sentry wrapper', () => {
    const error = new Error('boom');
    const hint = { tags: { component: 'policy_store' } };

    hostServices().reportError(error, hint);

    expect(Sentry.captureException).toHaveBeenCalledWith(error, hint);
  });

  // A placeholder event: useMockInternalEventsTracking rejects events without a definition,
  // and track only forwards whatever event the app names.
  it('forwards track to internal events', () => {
    const trackEventSpy = jest.spyOn(InternalEvents, 'trackEvent').mockImplementation(() => {});

    hostServices().track('some_event', { label: 'some_label' });

    expect(trackEventSpy).toHaveBeenCalledWith('some_event', { label: 'some_label' });
  });
});
