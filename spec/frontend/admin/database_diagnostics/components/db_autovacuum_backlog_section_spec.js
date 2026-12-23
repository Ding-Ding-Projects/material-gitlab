import { nextTick } from 'vue';
import { GlAlert, GlTableLite } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DbAutovacuumBacklogSection from '~/admin/database_diagnostics/components/db_autovacuum_backlog_section.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import {
  autovacuumBacklog,
  autovacuumBacklogEmpty,
  autovacuumBacklogTables,
  autovacuumBacklogWithoutFinding,
  vacuumActivity,
} from '../mock_data';

// Lets one example stand in a translated duration; the real helper answers otherwise.
let mockDuration;
jest.mock('~/lib/utils/datetime/date_calculation_utility', () => {
  const actual = jest.requireActual('~/lib/utils/datetime/date_calculation_utility');

  return {
    ...actual,
    approximateDuration: (seconds) => mockDuration ?? actual.approximateDuration(seconds),
  };
});

describe('DbAutovacuumBacklogSection component', () => {
  let wrapper;

  afterEach(() => {
    mockDuration = undefined;
  });

  const findStatusIcon = () => wrapper.findComponentByTestId('autovacuum-backlog-status-icon');
  const findCountBadge = () => wrapper.findByTestId('autovacuum-backlog-count');
  const findToggle = () => wrapper.findComponentByTestId('autovacuum-backlog-toggle');
  const findCollapse = () => wrapper.findComponentByTestId('autovacuum-backlog-details');
  const findEmpty = () => wrapper.findByTestId('autovacuum-backlog-empty');
  const findTable = () => wrapper.findComponentByTestId('autovacuum-backlog-table');
  const findTableRegion = () => wrapper.find('[role="region"]');
  const findIntro = () => wrapper.findByTestId('autovacuum-backlog-intro');
  const findWorkers = () => wrapper.findByTestId('autovacuum-backlog-workers');
  const findStatsReset = () => wrapper.findByTestId('autovacuum-backlog-stats-reset');
  const findCapped = () => wrapper.findByTestId('autovacuum-backlog-capped');
  const findVacuumingNowBadges = () => wrapper.findAllByTestId('autovacuum-backlog-vacuuming-now');
  const findVacuumDueBadges = () =>
    wrapper.findAllComponentsByTestId('autovacuum-backlog-vacuum-due');
  const findAnalyzeDueBadges = () =>
    wrapper.findAllComponentsByTestId('autovacuum-backlog-analyze-due');
  const findAnalyzeNotDue = () => wrapper.findAllByTestId('autovacuum-backlog-analyze-not-due');
  const findDisabledBadges = () => wrapper.findAllComponentsByTestId('autovacuum-backlog-disabled');
  const findAllAlerts = () => wrapper.findAllComponents(GlAlert);
  const findDocsLink = () => wrapper.findByTestId('autovacuum-backlog-docs-link');

  const createComponent = ({ props = {} } = {}) => {
    wrapper = mountExtended(DbAutovacuumBacklogSection, {
      propsData: {
        autovacuumBacklog: autovacuumBacklogWithoutFinding,
        ...props,
      },
    });
  };

  const expand = async () => {
    findToggle().vm.$emit('click');
    await nextTick();
  };

  describe('when a table is due and the check raises no finding', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a status icon, no count badge and no alert', () => {
      expect(findStatusIcon().exists()).toBe(true);
      expect(findCountBadge().exists()).toBe(false);
      expect(findAllAlerts()).toHaveLength(0);
    });

    it('keeps the details collapsed until toggled', async () => {
      expect(findCollapse().props('visible')).toBe(false);

      await expand();

      expect(findCollapse().props('visible')).toBe(true);
    });

    it('says which tables the panel lists, with the minimum of dead tuples, and in which order', () => {
      expect(findIntro().text()).toBe(
        'Tables over their vacuum threshold with more than 10,000 dead tuples. The furthest past their threshold are listed first.',
      );
    });

    it('renders the table with the dead tuples as a share of the threshold', () => {
      expect(findTable().props('items')).toEqual([
        {
          name: 'public.issues',
          vacuumingNow: false,
          autovacuumEnabled: true,
          deadTuples: '250,000 of 200,050 (124%)',
          lastVacuum: '1 day ago',
          analyzeDue: false,
          analyzeShare: '19% of threshold',
        },
      ]);
    });

    it('names the scrollable region after its table, not after the panel', () => {
      expect(findTableRegion().attributes('aria-label')).toBe('Autovacuum backlog tables');
    });

    it('marks the table as due for vacuum and as not due for analyze', () => {
      expect(findVacuumDueBadges()).toHaveLength(1);
      expect(findVacuumDueBadges().at(0).text()).toBe('Due');
      expect(findVacuumDueBadges().at(0).props('variant')).toBe('neutral');
      expect(findAnalyzeNotDue()).toHaveLength(1);
      expect(findAnalyzeNotDue().at(0).text()).toBe('Not due');
      expect(findVacuumingNowBadges()).toHaveLength(0);
      expect(findAnalyzeDueBadges()).toHaveLength(0);
      expect(findDisabledBadges()).toHaveLength(0);
    });

    it('reports the workers running now against the maximum', () => {
      expect(findWorkers().text()).toBe('Autovacuum workers running now: 0 of 3');
    });

    it('omits the statistics reset note', () => {
      expect(findStatsReset().exists()).toBe(false);
    });

    it('omits the cap note', () => {
      expect(findCapped().exists()).toBe(false);
    });

    it('links to the documented autovacuum backlog', () => {
      expect(findDocsLink().attributes('href')).toBe(
        '/help/administration/postgresql/vacuum#autovacuum-backlog',
      );
    });
  });

  describe('when a table is far past its threshold', () => {
    beforeEach(() => {
      createComponent({ props: { autovacuumBacklog } });
    });

    it('shows the warning of the check with its count', () => {
      expect(findAllAlerts()).toHaveLength(1);
      expect(findAllAlerts().at(0).props('variant')).toBe('warning');
      expect(findAllAlerts().at(0).text()).toBe(
        '1 table has more than 3 times the dead tuples that trigger autovacuum. Unless a bulk delete or update just finished, autovacuum is not keeping up with it.',
      );
      expect(findCountBadge().text()).toBe('1');
    });

    it('lists the tables in the order supplied, most urgent first', () => {
      expect(
        findTable()
          .props('items')
          .map((item) => item.name),
      ).toEqual(['public.web_hook_logs', 'public.ci_builds', 'public.issues']);
    });

    it('renders a table with a threshold of zero without a share or a vacuum time', () => {
      expect(findTable().props('items')[0]).toMatchObject({
        deadTuples: '12,000 of 0',
        lastVacuum: 'Not recorded',
        analyzeDue: true,
        analyzeShare: '104% of threshold',
        autovacuumEnabled: false,
      });
    });

    it('renders a table past its threshold with its share and the age of its last vacuum', () => {
      expect(findTable().props('items')[1]).toMatchObject({
        deadTuples: '4,500,000 of 1,800,050 (249%)',
        lastVacuum: '15 days ago',
        analyzeDue: false,
        analyzeShare: '9% of threshold',
        autovacuumEnabled: true,
      });
    });

    it('marks every table as due and each table with autovacuum disabled', () => {
      expect(findVacuumDueBadges()).toHaveLength(3);
      expect(findVacuumingNowBadges()).toHaveLength(0);
      expect(findAnalyzeDueBadges()).toHaveLength(1);
      expect(findAnalyzeDueBadges().at(0).props('variant')).toBe('neutral');
      expect(findDisabledBadges()).toHaveLength(1);
      expect(findDisabledBadges().at(0).text()).toBe('Autovacuum disabled');
      expect(findDisabledBadges().at(0).props('variant')).toBe('neutral');
    });

    it('says that every worker is running, because a table that is due waits for one', () => {
      expect(findWorkers().text()).toBe(
        'Autovacuum workers running now: 3 of 3. All are busy, so a due table waits for a free worker.',
      );
    });
  });

  describe('when a listed table is being vacuumed', () => {
    beforeEach(() => {
      createComponent({ props: { autovacuumBacklog, runningVacuums: vacuumActivity } });
    });

    it('marks it as vacuuming now in place of due', () => {
      expect(findVacuumingNowBadges()).toHaveLength(1);
      expect(findVacuumingNowBadges().at(0).text()).toBe('Vacuuming now');
      expect(findTable().props('items')[1]).toMatchObject({
        name: 'public.ci_builds',
        vacuumingNow: true,
      });
      expect(findVacuumDueBadges()).toHaveLength(2);
    });
  });

  describe('when every worker is running and no listed table waits for one', () => {
    const tables = autovacuumBacklogTables.slice(0, 2);

    describe('with every due table listed', () => {
      beforeEach(() => {
        createComponent({
          props: {
            autovacuumBacklog: { ...autovacuumBacklog, tables, tables_count: 2 },
            runningVacuums: vacuumActivity,
          },
        });
      });

      it('leaves out the note about waiting: one table is being vacuumed, the other has autovacuum disabled', () => {
        expect(findWorkers().text()).toBe('Autovacuum workers running now: 3 of 3');
      });
    });

    describe('with more due tables than are listed', () => {
      beforeEach(() => {
        createComponent({
          props: {
            autovacuumBacklog: { ...autovacuumBacklog, tables, tables_count: 3 },
            runningVacuums: vacuumActivity,
          },
        });
      });

      it('keeps the note about waiting, for the tables that are not listed', () => {
        expect(findWorkers().text()).toBe(
          'Autovacuum workers running now: 3 of 3. All are busy, so a due table waits for a free worker.',
        );
      });
    });
  });

  describe('when a vacuum runs on a table with autovacuum disabled', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog,
          runningVacuums: [{ schema_name: 'public', table_name: 'web_hook_logs' }],
        },
      });
    });

    it('marks the table as vacuuming now and keeps the disabled badge', () => {
      expect(findVacuumingNowBadges()).toHaveLength(1);
      expect(findVacuumDueBadges()).toHaveLength(2);
      expect(findDisabledBadges()).toHaveLength(1);
      expect(findTable().props('items')[0]).toMatchObject({
        name: 'public.web_hook_logs',
        vacuumingNow: true,
        autovacuumEnabled: false,
      });
    });
  });

  describe('when a vacuum runs on a table of the same name in another schema', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog,
          runningVacuums: [{ schema_name: 'gitlab_partitions_dynamic', table_name: 'ci_builds' }],
        },
      });
    });

    it('does not mark the listed table as vacuuming now', () => {
      expect(findVacuumingNowBadges()).toHaveLength(0);
      expect(findVacuumDueBadges()).toHaveLength(3);
    });
  });

  describe('when the threshold of a table is not a whole number', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: {
            ...autovacuumBacklogWithoutFinding,
            tables: [
              {
                ...autovacuumBacklogTables[2],
                dead_tuples: 212,
                vacuum_threshold: 70,
                vacuum_urgency: 2.99,
                modifications_since_analyze: 150,
                analyze_threshold: 150,
                analyze_urgency: 0.99,
              },
            ],
          },
        },
      });
    });

    it('shows the share that the check reports, not one from the rounded threshold', () => {
      expect(findTable().props('items')[0]).toMatchObject({
        deadTuples: '212 of 70 (299%)',
        analyzeShare: '99% of threshold',
      });
    });
  });

  // A threshold under 1 is shown as 0, and the check still sends a share for it.
  describe('when a threshold shown as zero comes with a share', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: {
            ...autovacuumBacklogWithoutFinding,
            tables: [
              {
                ...autovacuumBacklogTables[2],
                dead_tuples: 12000,
                vacuum_threshold: 0,
                vacuum_urgency: 60000,
                modifications_since_analyze: 12000,
                analyze_threshold: 0,
                analyze_urgency: 120000,
              },
            ],
          },
        },
      });
    });

    it('leaves the share out', () => {
      expect(findTable().props('items')[0]).toMatchObject({
        deadTuples: '12,000 of 0',
        analyzeShare: 'Threshold is 0',
      });
    });
  });

  describe('when the reported share times 100 is not a whole number as a float', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: {
            ...autovacuumBacklogWithoutFinding,
            tables: [
              {
                ...autovacuumBacklogTables[2],
                dead_tuples: 230060,
                vacuum_threshold: 200050,
                vacuum_urgency: 1.15,
                modifications_since_analyze: 29020,
                analyze_threshold: 100050,
                analyze_urgency: 0.29,
              },
            ],
          },
        },
      });
    });

    // 1.15 * 100 is 114.99999999999999 and 0.29 * 100 is 28.999999999999996.
    it('shows the share that the check reports, not one percent less', () => {
      expect(findTable().props('items')[0]).toMatchObject({
        deadTuples: '230,060 of 200,050 (115%)',
        analyzeShare: '29% of threshold',
      });
    });
  });

  describe('when tables are due and a worker is free', () => {
    beforeEach(() => {
      createComponent({
        props: { autovacuumBacklog: { ...autovacuumBacklog, workers: { running: 1, max: 3 } } },
      });
    });

    it('reports the workers without the note about waiting', () => {
      expect(findWorkers().text()).toBe('Autovacuum workers running now: 1 of 3');
    });
  });

  describe('when the running workers cannot be read', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: { ...autovacuumBacklog, workers: { running: null, max: 3 } },
        },
      });
    });

    it('says so instead of reporting zero or every worker as running', () => {
      expect(findWorkers().text()).toBe('Autovacuum workers running now: Not available');
    });
  });

  describe('when the statistics counters were reset', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: {
            ...autovacuumBacklogWithoutFinding,
            stats_reset: '2026-11-30T02:00:00.000Z',
          },
        },
      });
    });

    it('explains the reset with its time', () => {
      expect(findStatsReset().findComponent(TimeAgoTooltip).props('time')).toBe(
        '2026-11-30T02:00:00.000Z',
      );
      expect(findStatsReset().text()).toMatch(
        /^PostgreSQL reset its statistics counters .+, which set the dead tuple count of every table to zero\.$/,
      );
    });
  });

  describe('when the translated duration has an apostrophe', () => {
    beforeEach(() => {
      mockDuration = "moins d'une minute";
      createComponent();
    });

    it('shows it as it is, not as an HTML entity', () => {
      expect(findTable().props('items')[0].lastVacuum).toBe("moins d'une minute ago");
    });
  });

  describe('when more tables are due than are listed', () => {
    beforeEach(() => {
      createComponent({
        props: { autovacuumBacklog: { ...autovacuumBacklog, tables_count: 1234 } },
      });
    });

    it('says under the table how many are listed, of how many', () => {
      expect(findCapped().text()).toBe('Only the first 3 of 1,234 tables are listed.');
    });
  });

  describe('when a table has no analyze threshold to compare with', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: {
            ...autovacuumBacklogWithoutFinding,
            tables: [
              { ...autovacuumBacklogTables[2], analyze_threshold: 0, analyze_urgency: null },
            ],
          },
        },
      });
    });

    it('says so in place of a share', () => {
      expect(findTable().props('items')[0].analyzeShare).toBe('Threshold is 0');
    });
  });

  describe('when no table is due', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: { ...autovacuumBacklogEmpty, stats_reset: '2026-11-30T02:00:00.000Z' },
        },
      });
    });

    it('says so instead of the table', () => {
      expect(findEmpty().text()).toBe(
        'No table with more than 10,000 dead tuples is over its vacuum threshold.',
      );
      expect(wrapper.findComponent(GlTableLite).exists()).toBe(false);
    });

    it('still reports the workers and the statistics reset that can explain an empty list', () => {
      expect(findToggle().exists()).toBe(true);
      expect(findWorkers().text()).toBe('Autovacuum workers running now: 0 of 3');
      expect(findStatsReset().exists()).toBe(true);
    });
  });

  describe('when no table is due and every worker is running', () => {
    beforeEach(() => {
      createComponent({
        props: {
          autovacuumBacklog: { ...autovacuumBacklogEmpty, workers: { running: 3, max: 3 } },
        },
      });
    });

    it('leaves out the note about waiting', () => {
      expect(findWorkers().text()).toBe('Autovacuum workers running now: 3 of 3');
    });
  });
});
