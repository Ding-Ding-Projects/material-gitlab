import { mount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';
import waitForPromises from 'helpers/wait_for_promises';
import { getScrollingElement } from '~/lib/utils/panels';
import { scrollToElement } from '~/lib/utils/scroll_utils';
import Log from '~/ci/job_details/components/log/log.vue';
import LogLine from '~/ci/job_details/components/log/line.vue';
import LogLineHeader from '~/ci/job_details/components/log/line_header.vue';
import LineNumber from '~/ci/job_details/components/log/line_number.vue';
import { logLinesParser } from '~/ci/job_details/store/utils';
import {
  mockJobLog,
  mockJobLogLineCount,
  mockContentSubsection,
  mockTruncatedBottomSection,
} from './mock_data';

const mockPagePath = 'project/-/jobs/99';

jest.mock('~/lib/utils/scroll_utils');
jest.mock('~/lib/utils/panels');

describe('Job Log', () => {
  let wrapper;
  let actions;
  let initialState;
  let store;
  let toggleCollapsibleLineMock;

  Vue.use(Vuex);

  const createComponent = (props) => {
    store = new Vuex.Store({ actions, state: initialState });

    wrapper = mount(Log, {
      provide: {
        pagePath: mockPagePath,
      },
      propsData: {
        ...props,
      },
      store,
    });
  };

  beforeEach(() => {
    toggleCollapsibleLineMock = jest.fn();
    actions = {
      toggleCollapsibleLine: toggleCollapsibleLineMock,
      setupFullScreenListeners: jest.fn(),
    };

    const { lines, sections } = logLinesParser(mockJobLog);

    initialState = {
      jobLog: lines,
      jobLogSections: sections,
      isJobLogComplete: true,
    };
  });

  const findLogLines = () => wrapper.findAllComponents(LogLine);
  const findLineNumbers = () => wrapper.findAllComponents(LineNumber);
  const findLineHeader = () => wrapper.findComponent(LogLineHeader);
  const findLineHeaders = () => wrapper.findAllComponents(LogLineHeader);
  const findLoaderAnimation = () => wrapper.find('.loader-animation');

  describe('job log', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows completed job', () => {
      expect(findLineHeaders()).toHaveLength(2);
      expect(findLogLines()).toHaveLength(5);

      expect(findLoaderAnimation().exists()).toBe(false);
    });
  });

  describe('line numbers', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a line number for each line %d with an href', () => {
      for (let i = 0; i < mockJobLogLineCount; i += 1) {
        const w = findLineNumbers().at(i);

        expect(w.text()).toBe(`${i + 1}`);
        expect(w.attributes('href')).toBe(`${mockPagePath}#L${i + 1}`);
      }
    });
  });

  describe('collapsible sections', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a clickable header section', () => {
      expect(findLineHeader().attributes('role')).toBe('button');
    });

    it('renders an icon with the open state', () => {
      expect(findLineHeader().find('[data-testid="chevron-lg-down-icon"]').exists()).toBe(true);
    });

    describe('on click header section', () => {
      it('calls toggleCollapsibleLine', () => {
        findLineHeader().trigger('click');

        expect(toggleCollapsibleLineMock).toHaveBeenCalled();
      });

      it('emits toggle-collapsible-line event', () => {
        findLineHeader().trigger('click');

        expect(wrapper.emitted('toggle-collapsible-line')).toStrictEqual([[]]);
      });
    });

    describe('duration', () => {
      it('shows duration', () => {
        expect(findLineHeader().props('duration')).toBe('00:00');
        expect(findLineHeader().props('hideDuration')).toBe(false);
      });

      it('hides duration', () => {
        initialState.jobLogSections['resolve-secrets'].hideDuration = true;

        createComponent();

        expect(findLineHeader().props('duration')).toBe('00:00');
        expect(findLineHeader().props('hideDuration')).toBe(true);
      });
    });

    describe('when a section is collapsed', () => {
      beforeEach(() => {
        initialState.jobLogSections['prepare-executor'].isClosed = true;

        createComponent();
      });

      it('hides lines in section', () => {
        expect(findLineNumbers().wrappers.map((w) => w.text())).toEqual([
          '1',
          '2',
          '3',
          '4',
          // closed section not shown
          '7',
        ]);
      });
    });

    describe('when a section is collapsed after the log renders', () => {
      beforeEach(() => {
        createComponent();
      });

      it('hides lines in section', async () => {
        store.state.jobLogSections['prepare-executor'].isClosed = true;
        await nextTick();

        expect(findLineNumbers().wrappers.map((w) => w.text())).toEqual(['1', '2', '3', '4', '7']);
      });
    });

    describe('when lines are added after the log renders', () => {
      beforeEach(() => {
        const { lines, sections } = logLinesParser(mockJobLog.slice(0, -1));
        initialState = { jobLog: lines, jobLogSections: sections, isJobLogComplete: false };
        createComponent();
      });

      it('shows the added lines', async () => {
        const countBefore = findLineNumbers().length;
        const { lines, sections } = logLinesParser(mockJobLog, {
          currentLines: store.state.jobLog,
          currentSections: store.state.jobLogSections,
        });
        store.state.jobLog = lines;
        store.state.jobLogSections = sections;
        await nextTick();

        expect(countBefore).toBeLessThan(mockJobLogLineCount);
        expect(findLineNumbers()).toHaveLength(mockJobLogLineCount);
      });
    });

    describe('with nested sections', () => {
      const createWithClosedSection = (sectionName) => {
        const { lines, sections } = logLinesParser(mockContentSubsection);
        sections[sectionName].isClosed = true;
        initialState = { jobLog: lines, jobLogSections: sections, isJobLogComplete: true };
        createComponent();
      };
      const visibleLineNumbers = () => findLineNumbers().wrappers.map((w) => w.text());

      describe('when the outer section is closed', () => {
        beforeEach(() => {
          createWithClosedSection('mock-section');
        });

        it('hides the lines of its open sub sections', () => {
          expect(visibleLineNumbers()).toEqual(['1', '8']);
        });
      });

      describe('when a sub section is closed', () => {
        beforeEach(() => {
          createWithClosedSection('sub-section');
        });

        it('hides only the lines of that sub section', () => {
          expect(visibleLineNumbers()).toEqual(['1', '2', '3', '7', '8']);
        });
      });
    });

    describe('when a closed section has no end', () => {
      beforeEach(() => {
        const { lines, sections } = logLinesParser(mockTruncatedBottomSection);
        sections['mock-section'].isClosed = true;
        initialState = { jobLog: lines, jobLogSections: sections, isJobLogComplete: true };
        createComponent();
      });

      it('hides every line after the section header', () => {
        expect(findLineNumbers().wrappers.map((w) => w.text())).toEqual(['1']);
      });
    });
  });

  describe('anchor scrolling', () => {
    afterEach(() => {
      window.location.hash = '';
    });

    describe('when hash is not present', () => {
      it('does not scroll to line number', async () => {
        createComponent();

        await waitForPromises();

        expect(wrapper.find('#L9').exists()).toBe(false);
        expect(scrollToElement).not.toHaveBeenCalled();
      });
    });

    describe('when hash is present', () => {
      beforeEach(() => {
        window.location.hash = '#L6';
      });

      it('scrolls to line number', async () => {
        createComponent();
        await waitForPromises();

        wrapper.vm.$store.state.jobLog = logLinesParser(mockJobLog, [], '#L6').lines;
        await waitForPromises();

        expect(scrollToElement).toHaveBeenCalledTimes(1);

        wrapper.vm.$store.state.jobLog = logLinesParser(mockJobLog, [], '#L6').lines;
        await waitForPromises();

        expect(scrollToElement).toHaveBeenCalledTimes(1);
      });

      it('offsets the scroll by the sticky top bar bottom so the line is not hidden behind it', async () => {
        const topBar = document.createElement('div');
        topBar.className = 'js-job-log-top-bar';
        jest.spyOn(topBar, 'getBoundingClientRect').mockReturnValue({ bottom: 139 });
        jest.spyOn(document, 'querySelector').mockImplementation((selector) => {
          return selector === '.js-job-log-top-bar' ? topBar : null;
        });
        getScrollingElement.mockReturnValue({
          getBoundingClientRect: () => ({ top: 57 }),
        });

        createComponent();
        await waitForPromises();

        wrapper.vm.$store.state.jobLog = logLinesParser(mockJobLog, [], '#L6').lines;
        await waitForPromises();

        expect(scrollToElement).toHaveBeenCalledWith(null, { offset: -82 });
      });

      it('line number within collapsed section is visible', () => {
        initialState.jobLog = logLinesParser(mockJobLog, [], '#L6').lines;

        createComponent();

        expect(wrapper.find('#L6').exists()).toBe(true);
      });
    });

    describe('with search results', () => {
      it('passes isHighlighted prop correctly', () => {
        const mockSearchResults = [
          {
            offset: 1002,
            content: [
              {
                text: 'Using Docker executor with image dev.gitlab.org3',
              },
            ],
            section: 'prepare-executor',
            lineNumber: 3,
          },
        ];

        createComponent({ searchResults: mockSearchResults });

        expect(findLineHeaders().at(0).props('isHighlighted')).toBe(true);
        expect(findLineHeaders().at(1).props('isHighlighted')).toBe(false);
      });
    });

    describe('when job is running', () => {
      it('shows three dots loader', () => {
        initialState.isJobLogComplete = false;

        createComponent();

        expect(findLoaderAnimation().exists()).toBe(true);
      });
    });
  });
});
