<script>
import { GlBadge, GlLink, GlSprintf, GlTableLite } from '@gitlab/ui';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import { approximateDuration } from '~/lib/utils/datetime/date_calculation_utility';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import DiagnosticsSection from './diagnostics_section.vue';

const AUTOVACUUM_BACKLOG_DOCS_URL = helpPagePath('administration/postgresql/vacuum', {
  anchor: 'autovacuum-backlog',
});

const PERCENT_FORMAT = { style: 'percent', maximumFractionDigits: 0 };
const FULL = 100;

export default {
  name: 'DbAutovacuumBacklogSection',
  components: {
    GlBadge,
    GlLink,
    GlSprintf,
    GlTableLite,
    DiagnosticsSection,
    TimeAgoTooltip,
  },
  props: {
    autovacuumBacklog: {
      type: Object,
      required: true,
    },
    // The vacuums running now, as the vacuum activity panel lists them.
    runningVacuums: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  computed: {
    tables() {
      return this.autovacuumBacklog.tables || [];
    },
    hasTables() {
      return this.tables.length > 0;
    },
    workers() {
      return this.autovacuumBacklog.workers || {};
    },
    // The check lists and counts a table only when it has more dead tuples than this.
    minimum() {
      return formatNumber(this.autovacuumBacklog.min_dead_tuples);
    },
    intro() {
      return sprintf(
        s__(
          'DatabaseDiagnostics|Tables over their vacuum threshold with more than %{minimum} dead tuples. The furthest past their threshold are listed first.',
        ),
        { minimum: this.minimum },
        false,
      );
    },
    emptyNote() {
      return sprintf(
        s__(
          'DatabaseDiagnostics|No table with more than %{minimum} dead tuples is over its vacuum threshold.',
        ),
        { minimum: this.minimum },
        false,
      );
    },
    // A null count means the database role cannot see other sessions, which is not zero workers.
    workersLabel() {
      const { running, max } = this.workers;

      if (running == null) return s__('DatabaseDiagnostics|Not available');

      return sprintf(s__('DatabaseDiagnostics|%{running} of %{max}'), { running, max });
    },
    everyWorkerRunning() {
      const { running, max } = this.workers;

      return running != null && running >= max;
    },
    // Every listed table is due. It waits for a worker when autovacuum is enabled for it and
    // no vacuum of it is running. Only then is a busy set of workers the reason it is still due.
    // A cut list leaves out due tables that the panel has no details of, and takes them as waiting.
    hasWaitingTables() {
      return this.capped || this.rows.some((row) => row.autovacuumEnabled && !row.vacuumingNow);
    },
    workersMessage() {
      if (this.hasWaitingTables && this.everyWorkerRunning) {
        return s__(
          'DatabaseDiagnostics|Autovacuum workers running now: %{workers}. All are busy, so a due table waits for a free worker.',
        );
      }

      return s__('DatabaseDiagnostics|Autovacuum workers running now: %{workers}');
    },
    capped() {
      return this.autovacuumBacklog.tables_count > this.tables.length;
    },
    // The noun agrees with the total, so the plural form is chosen by it. The result is
    // rendered as text, so the parameters are not HTML-escaped.
    cappedNote() {
      const total = this.autovacuumBacklog.tables_count;

      return sprintf(
        n__(
          'DatabaseDiagnostics|Only the first %{count} of %{total} table is listed.',
          'DatabaseDiagnostics|Only the first %{count} of %{total} tables are listed.',
          total,
        ),
        { count: this.tables.length, total: formatNumber(total) },
        false,
      );
    },
    vacuumingNow() {
      return new Set(
        this.runningVacuums.map(
          ({ schema_name: schema, table_name: table }) => `${schema}.${table}`,
        ),
      );
    },
    // Tables arrive with the most urgent first, so no ordering is applied here.
    rows() {
      return this.tables.map((table) => {
        const name = `${table.schema_name}.${table.table_name}`;

        return {
          name,
          vacuumingNow: this.vacuumingNow.has(name),
          autovacuumEnabled: table.autovacuum_enabled !== false,
          deadTuples: this.deadTuplesLabel(table),
          lastVacuum: this.lastVacuumLabel(table),
          analyzeDue: Boolean(table.analyze_due),
          analyzeShare: this.analyzeShareLabel(table),
        };
      });
    },
  },
  methods: {
    // The check sends the urgency already rounded down to two decimals, so 100% is shown only
    // from the threshold on. Math.round only removes float noise (0.29 * 100 is
    // 28.999999999999996), where Math.floor would show 28%. No share is shown for a threshold
    // displayed as zero, where any dead tuple or changed row is past it.
    percentOfThreshold(urgency, threshold) {
      if (!threshold || urgency == null) return null;

      return Math.round(urgency * FULL);
    },
    percentLabel(percent) {
      return formatNumber(percent / FULL, PERCENT_FORMAT);
    },
    deadTuplesLabel(table) {
      const counts = {
        deadTuples: formatNumber(table.dead_tuples),
        threshold: formatNumber(table.vacuum_threshold),
      };
      const percent = this.percentOfThreshold(table.vacuum_urgency, table.vacuum_threshold);

      if (percent == null) {
        return sprintf(s__('DatabaseDiagnostics|%{deadTuples} of %{threshold}'), counts, false);
      }

      return sprintf(
        s__('DatabaseDiagnostics|%{deadTuples} of %{threshold} (%{percent})'),
        { ...counts, percent: this.percentLabel(percent) },
        false,
      );
    },
    analyzeShareLabel(table) {
      const percent = this.percentOfThreshold(table.analyze_urgency, table.analyze_threshold);

      // The check sends no urgency only for a threshold of 0.
      if (percent == null) return s__('DatabaseDiagnostics|Threshold is 0');

      return sprintf(
        s__('DatabaseDiagnostics|%{percent} of threshold'),
        { percent: this.percentLabel(percent) },
        false,
      );
    },
    // A missing time can mean never vacuumed or a statistics reset, hence "not recorded".
    lastVacuumLabel(table) {
      if (table.vacuum_age_seconds == null) return s__('DatabaseDiagnostics|Not recorded');

      // Rendered as text: escaping would show the apostrophe of a translated duration as an entity.
      return sprintf(
        s__('DatabaseDiagnostics|%{duration} ago'),
        { duration: approximateDuration(table.vacuum_age_seconds) },
        false,
      );
    },
  },
  fields: [
    { key: 'name', label: s__('DatabaseDiagnostics|Table') },
    { key: 'vacuumStatus', label: s__('DatabaseDiagnostics|Vacuum status') },
    { key: 'deadTuples', label: s__('DatabaseDiagnostics|Dead tuples and vacuum threshold') },
    { key: 'lastVacuum', label: s__('DatabaseDiagnostics|Last vacuum') },
    { key: 'analyzeStatus', label: s__('DatabaseDiagnostics|Analyze status') },
  ],
  autovacuumBacklogDocsUrl: AUTOVACUUM_BACKLOG_DOCS_URL,
};
</script>

<template>
  <section>
    <diagnostics-section
      :title="s__('DatabaseDiagnostics|Autovacuum backlog')"
      :severity="autovacuumBacklog.severity"
      :findings="autovacuumBacklog.findings"
      testid-prefix="autovacuum-backlog"
    >
      <p class="gl-text-sm gl-text-subtle" data-testid="autovacuum-backlog-intro">
        {{ intro }}
      </p>

      <p class="gl-text-sm" data-testid="autovacuum-backlog-workers">
        <gl-sprintf :message="workersMessage">
          <template #workers>
            <strong>{{ workersLabel }}</strong>
          </template>
        </gl-sprintf>
      </p>

      <p
        v-if="autovacuumBacklog.stats_reset"
        class="gl-text-sm gl-text-subtle"
        data-testid="autovacuum-backlog-stats-reset"
      >
        <gl-sprintf
          :message="
            s__(
              'DatabaseDiagnostics|PostgreSQL reset its statistics counters %{timeAgo}, which set the dead tuple count of every table to zero.',
            )
          "
        >
          <template #timeAgo>
            <time-ago-tooltip :time="autovacuumBacklog.stats_reset" />
          </template>
        </gl-sprintf>
      </p>

      <p v-if="!hasTables" class="gl-text-sm gl-text-subtle" data-testid="autovacuum-backlog-empty">
        {{ emptyNote }}
      </p>

      <!-- The page can be narrower than the viewport, for example beside an open side panel. -->
      <div
        v-else
        class="gl-overflow-x-auto"
        role="region"
        tabindex="0"
        :aria-label="s__('DatabaseDiagnostics|Autovacuum backlog tables')"
      >
        <gl-table-lite
          :items="rows"
          :fields="$options.fields"
          stacked="md"
          data-testid="autovacuum-backlog-table"
        >
          <template #cell(name)="{ item }">
            <code>{{ item.name }}</code>
          </template>

          <!-- Neutral badges: only the finding says a table is a problem, as the status icon does. -->
          <template #cell(vacuumStatus)="{ item }">
            <div
              class="gl-flex gl-flex-wrap gl-items-center gl-justify-end gl-gap-2 @md/panel:gl-justify-start"
            >
              <gl-badge
                v-if="item.vacuumingNow"
                variant="info"
                data-testid="autovacuum-backlog-vacuuming-now"
              >
                {{ s__('DatabaseDiagnostics|Vacuuming now') }}
              </gl-badge>
              <gl-badge v-else variant="neutral" data-testid="autovacuum-backlog-vacuum-due">
                {{ s__('DatabaseDiagnostics|Due') }}
              </gl-badge>
              <gl-badge
                v-if="!item.autovacuumEnabled"
                variant="neutral"
                data-testid="autovacuum-backlog-disabled"
              >
                {{ s__('DatabaseDiagnostics|Autovacuum disabled') }}
              </gl-badge>
            </div>
          </template>

          <template #cell(analyzeStatus)="{ item }">
            <div
              class="gl-flex gl-flex-wrap gl-items-center gl-justify-end gl-gap-2 @md/panel:gl-justify-start"
            >
              <gl-badge
                v-if="item.analyzeDue"
                variant="neutral"
                data-testid="autovacuum-backlog-analyze-due"
              >
                {{ s__('DatabaseDiagnostics|Due') }}
              </gl-badge>
              <span v-else data-testid="autovacuum-backlog-analyze-not-due">
                {{ s__('DatabaseDiagnostics|Not due') }}
              </span>
              <span class="gl-text-subtle">{{ item.analyzeShare }}</span>
            </div>
          </template>
        </gl-table-lite>
      </div>

      <p
        v-if="capped"
        class="gl-mt-3 gl-text-sm gl-text-subtle"
        data-testid="autovacuum-backlog-capped"
      >
        {{ cappedNote }}
      </p>

      <p class="gl-mt-3 gl-text-sm">
        <gl-link
          :href="$options.autovacuumBacklogDocsUrl"
          target="_blank"
          data-testid="autovacuum-backlog-docs-link"
          >{{ s__('DatabaseDiagnostics|Learn more about the autovacuum backlog.') }}</gl-link
        >
      </p>
    </diagnostics-section>
  </section>
</template>
