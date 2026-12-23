import {
  autovacuumBacklog,
  autovacuumBacklogWithoutFinding,
  autovacuumBacklogEmpty,
  vacuumActivity,
} from 'jest/admin/database_diagnostics/mock_data';
import DbAutovacuumBacklogSection from './db_autovacuum_backlog_section.vue';

export default {
  title: 'admin/database_diagnostics/components/db_autovacuum_backlog_section',
  component: DbAutovacuumBacklogSection,
  parameters: {
    docs: {
      description: {
        component:
          'Lists the tables whose dead tuples exceed their autovacuum threshold and how far past it each one is, with the number of autovacuum workers running. Warns when a table is far past its threshold. Details start collapsed, so use the Details toggle to reveal the table.',
      },
    },
  },
  argTypes: {
    autovacuumBacklog: { control: false },
    runningVacuums: { control: false },
  },
};

const Template = (args, { argTypes }) => ({
  props: Object.keys(argTypes),
  components: { DbAutovacuumBacklogSection },
  template: '<db-autovacuum-backlog-section v-bind="$props" />',
});

// A threshold of zero with autovacuum disabled, which raises the warning, and two tables past
// their threshold. Every worker is running, so the workers line says that a due table waits.
export const Default = Template.bind({});
Default.args = { autovacuumBacklog };

// A vacuum is running on public.ci_builds, which is past its threshold but raises no warning.
export const VacuumingNow = Template.bind({});
VacuumingNow.args = { autovacuumBacklog, runningVacuums: vacuumActivity };

export const WithoutFinding = Template.bind({});
WithoutFinding.args = { autovacuumBacklog: autovacuumBacklogWithoutFinding };

// The database role cannot see other sessions, so the worker count is unknown, not zero.
export const WorkersNotAvailable = Template.bind({});
WorkersNotAvailable.args = {
  autovacuumBacklog: { ...autovacuumBacklogWithoutFinding, workers: { running: null, max: 3 } },
};

// PostgreSQL reset its counters, so the dead tuple counts started again from zero.
export const StatisticsReset = Template.bind({});
StatisticsReset.args = {
  autovacuumBacklog: {
    ...autovacuumBacklogWithoutFinding,
    stats_reset: '2026-11-30T02:00:00.000Z',
  },
};

// More tables are over their threshold than the check lists.
export const ListCut = Template.bind({});
ListCut.args = { autovacuumBacklog: { ...autovacuumBacklog, tables_count: 1234 } };

// No table is over its threshold, as right after a statistics reset, which the note then explains.
export const Empty = Template.bind({});
Empty.args = {
  autovacuumBacklog: { ...autovacuumBacklogEmpty, stats_reset: '2026-11-30T02:00:00.000Z' },
};
