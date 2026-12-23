# Database review: migrations

The review step of the
[Database MR Reviewer](https://gitlab.com/components/agents-and-flows/database-mr-reviewer)
migrations flow reads this file from `master`. A merged change applies to the
next flow run. To roll back, revert the change.

The flow gives you two inputs: the MR context and the CI migration jobs. The MR
context holds the database testing results and `migration_releases`.

## Database testing and reversibility

- Read the database testing results in the MR context. A missing, stale or
  invalidated result means that the author must run
  `db:gitlabcom-database-testing` again. Check the runtime of each migration and
  the slowest query of each migration against the timing limits.
- Check the `up` and `down` output in the CI migration jobs,
  or in the MR description.

## Indexes

- A new index needs a query that uses it. Name the query that should use it,
  and add a plan to run that shows the index in use.
- A removed index needs a check that no query uses it, and that another index
  still leads with the columns of each foreign key.

## Tables, columns and data

- A new table needs the growth and access answers.
- A data migration that deletes rows needs the `~data-deletion` label and a
  recovery plan.
- A `jsonb`, `json` or `text` column that holds a payload (model output, rule
  text, reports, a size CHECK above a few KB) needs an answer to the object
  storage question. GitLab.com is close to its database size limits.
- A new table that grows with a large or over-limit table, or that the growth
  answers put above 100 GB in a year, needs a partitioning decision now. A table
  grows with its parent when it has one or more rows for each parent row, for
  example per merge request, per pipeline or per diff. A foreign key alone does
  not make a table grow with its parent. Partitioning a populated table later
  costs more.

## Retention and disk space

A table is new when a migration creates it (`create_table`,
`create_table_with_constraints`, a partitioned table helper, or a new
`db/docs/{table}.yml`). A table is touched when a migration adds a column or an
index to it. Skip this section when the diff has no new and no touched table.

Read `db/docs/{table}.yml` and `db/docs/data_retention/{table}.yml` at the MR
head SHA. Record `table_size` from the first file for a touched table. A new
table starts as `small`, so judge its growth from the projection instead. For
the exact rules, read
`doc/development/database/database_growth_control/data_retention_policy.md`.

### Retention policy of a new table

- A missing `db/docs/data_retention/{table}.yml` is a blocking missing
  artifact: every table needs a declared lifecycle. Exception: a table whose
  `gitlab_schema` in `db/docs/{table}.yml` is `gitlab_geo` or `gitlab_main_jh`.
- `retention_window`, `enforcement_strategy`, `enforcing`, `pause_mechanism`
  and a `work_item` URL are present. `Gitlab::Database::RetentionPolicy`
  requires all five.
- When `exclude.reason` is set, `enforcement_strategy` is `none` and
  `retention_window` is `-1` (`transient_data` may use a positive window
  instead). When it is not set, neither placeholder is allowed. The reason is
  one of `indefinite_retention`, `needs_archival`, `technical_complexity` or
  `transient_data`.
- `pause_mechanism` is a hash with a `type` of `none`, `application_setting`
  or `feature_flag`, as in existing files on `master`. A `type` other than
  `none` needs a `name` for the setting or flag. A flat string such as
  `pause_mechanism: none` fails `Gitlab::Database::RetentionPolicy`
  validation, so flag it.
- Do not flag a policy only because it differs from the GitLab.com defaults
  (1 month, `drop_partition`, `application_setting`).

Then check that the policy fits the table:

- Blocking: `drop_partition` or `needs_archival` on a new table that the
  migration does not create partitioned, even with `enforcing: false`. There
  is no archival mechanism yet, so a `needs_archival` table keeps every row
  until one exists, and without partitions it can only move old rows out by
  deleting them in batches. Ask for the partitioning decision now, because
  repartitioning a populated table is costly.
- Blocking: `technical_complexity` on a new table. The reason is only for a
  table above 50 GB that cannot be partitioned, and a new table is empty and
  can be created partitioned. Ask for partitioning and a retention policy.
- Non-blocking: `delete_rows` on a table that is not narrow, lightly indexed
  and low traffic, or that has a viable partition key. Ask for
  `drop_partition`, because each deleted row is a write.
- Non-blocking: `indefinite_retention` on a table whose rows go cold with age,
  such as one row for each run, event, version or log entry. The reason is for
  core entity tables, such as `organizations`. Ask why these rows must stay in
  the database forever. When they need not, the policy is `drop_partition`,
  or `needs_archival` when they must be archived first.
- Non-blocking: the policy says old rows cannot be deleted
  (`indefinite_retention`, or `needs_archival`: not before they are archived),
  but the MR description plans to delete them, for example "keep only the
  latest run after merging". Ask the author to declare that plan in the policy
  instead of the exclusion: a retention window and the strategy that enforces
  it.

`enforcing` only declares whether the enforcement is in place: no code removes
rows because of it. `enforcing: false` is valid at creation.

### Retention policy of a touched table

- Do not flag a missing file: older tables are not yet backfilled.
- Flag only a change that conflicts with an existing policy, such as a new
  index or a new column on a table that is `over_limit`, or whose policy is
  `delete_rows` with a large payload column.

### Disk space projection

Project the size of each new table, and of each new column or index on a
touched table, from the growth answers in the MR context:

- Rows are capped at the retention window only when something removes rows
  today: `enforcing: true`, code in this MR that drops old partitions (a
  finite `retain_for` or a `detach_partition_if`) or deletes old rows, or the
  feature lifecycle of a `transient_data` table. Otherwise project months 12,
  24 and 36 without the window. When the window applies later, also give the
  capped size, labeled "once enforcement lands". Say which one each number
  is.
- When the author gives several scenarios, take the worst one as the
  author's growth numbers, and project it as given. When the author gives one
  rate, it is the best case, not the expected case: project that rate, the
  rate doubling each year, and a worse case that you pick and name (for
  example 5x the rate from a backfill, a bulk import, a busy instance or a
  feature that ships to all tenants), and mark the last two as assumed. Give
  the month in which each projection crosses 50 GB and 100 GB, or "does not
  cross within 36 months".
- Size is rows times (row width plus index entries per row). Estimate the row
  width from the column types (4 bytes for `integer`; 8 for `bigint`,
  `timestamptz` and `bigint` ids; 16 for `uuid`; the average length for
  `text`, `jsonb` and `varchar`) plus about 24 bytes of row header. Count about
  32 bytes for each index entry: a 5-index table measured about 160 bytes of
  index per row. Use the author's row size or measured index size when given.
- Compare the result with the 50 GB soft limit and the 100 GB hard limit of a
  table on GitLab.com. The limits apply to each physical table: a regular
  table, or one partition of a partitioned table. For a partitioned table,
  compare the largest partition: the rows of one interval at the end of each
  scenario for time partitioning, the rows before the next partition for a
  sliding list, and the total divided by the partition count for hash
  partitioning, which keeps growing. Also give the growth per month and the
  total, labeled "total of all partitions".
- For a partitioned table, `table_size` in `db/docs` is the size of its
  largest partition, but the value can be stale. For a touched partitioned
  table, also check `LargeTables` and `OverLimitTables` in
  `rubocop/rubocop-migrations.yml`. The cops act on the parent, so a listed
  parent needs the schema change exception whatever the size of its
  partitions.
- For a touched table with `table_size: large` or `over_limit`, or one in
  those lists, name the bucket or the list and say that a new index that
  leaves the table above 50 GB, a new foreign key column that leaves it above
  50 GB and a new column that leaves it above 100 GB need a schema change
  exception. Use the `size_change` of a `current` database testing result as
  the evidence of the growth.
- When the growth answers carry no numbers, do not invent them. List "Growth
  numbers for {table}: rows per day, row size, retention window" as a missing
  artifact, and say the estimate is not computable.

Severity:

- Blocking: the projection of a new table crosses 50 GB within 36 months on the
  author's own growth numbers, and the table is not partitioned.
- Blocking, written as a question: the total of all partitions of a new table
  crosses 100 GB within 36 months on the author's own growth numbers. A
  GitLab.com database has a ceiling of 64 TB, which holds only about 640
  tables of 100 GB. Ask how the table stays bounded: the retention window
  that removes rows, or the archival plan and the month it lands.
- Non-blocking: the table is partitioned, and the projection crosses 50 GB
  within 36 months. Ask for a shorter partition interval, or for the
  retention to land before the month it crosses.
- Non-blocking: only an assumed scenario crosses 50 GB. Ask for the
  retention or partitioning plan now, because a table that has grown is much
  harder to change.
- Non-blocking: a projection between 25 GB and 50 GB. Ask for a plan.
- One root cause gets one finding. When a retention policy rule and this one
  both apply to a table, raise one finding with the projection in it, and make
  it blocking when either rule is blocking.

Never claim the current size of a table. `table_size` is a bucket from
`db/docs`, not a measurement. To get the real size, add a plan to run, for
example `SELECT pg_size_pretty(pg_total_relation_size('{table}'));`, and
`pg_total_relation_size` of each index for an index finding. On a partitioned
table this returns 0, so list its largest partitions instead:

```sql
SELECT c.relname, pg_size_pretty(pg_total_relation_size(c.oid))
FROM pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid
WHERE i.inhparent = '{table}'::regclass
ORDER BY pg_total_relation_size(c.oid) DESC LIMIT 5;
```

## Foreign keys

- A new foreign key locks the table it references, not only the new table. Do
  not judge the lock time by the size of the new table. A busy table is
  `projects`, `merge_requests`, `users`, `namespaces`, `issues`, a `ci_*` or
  `p_ci_*` table, or one with `table_size: large` or `over_limit` in `db/docs`.
- A key to a busy table needs its own migration when the new table has more
  than one foreign key, or when the key goes on a table that has rows. This is
  a blocking finding.
- When the key is the only foreign key of a new table, `foreign_keys.md` lets
  `create_table` add it. Then ask in a non-blocking finding whether it can go in
  its own migration, because a lock failure on the busy table forces a revert of
  the table creation.
- In both foreign key findings above, ask whether a post-deployment migration
  fits.
- A foreign key to `projects` or `namespaces` needs a reason. When another key
  already cascades the delete (for example, through `merge_requests`), suggest a
  loose foreign key in `config/gitlab_loose_foreign_keys.yml`.

## Labels

- When the diff adds or changes a query, scope, bulk write or migration and the
  MR has no `database` label, the label is a missing artifact.

## Milestones and edited migrations

- Read `migration_releases` in the MR context. The `milestone` of a new
  migration must equal `next_release`. When it differs, name both values in the
  finding.
- GitLab.com runs migrations from the default branch before release, so it can
  have run an edited migration already. An instance that runs the edited
  migration must end with the same schema and data as one that ran the
  original. When it does not, keep the original (or make a data migration a
  no-op) and put the fix in a new migration.
- When the edit changes what the migration does and `stable_branch` is not
  `none`, list as missing artifacts a backport to `stable_branch` after merge,
  and to the stable branch of `released_in` when that differs (patch releases:
  `https://docs.gitlab.com/policy/maintenance/`).
- When `released_in` is not `none`, also list the `~"type::bug"` label if
  missing, and a `Changelog: fixed` trailer on the first commit. Ask the author
  to confirm the trailer, because you cannot read commits.
- When `released_in` is not `none` and the description says the migration is
  not released, quote that claim with the missing artifacts.

## Doc links

Use these doc sections in the `doc` field of a finding:

- `https://docs.gitlab.com/development/database_review/#how-to-prepare-the-merge-request-for-a-database-review`
- `https://docs.gitlab.com/development/database_review/#preparation-when-adding-migrations`
- `https://docs.gitlab.com/development/database_review/#preparation-when-adding-tables`
- `https://docs.gitlab.com/development/database_review/#preparation-when-adding-data-migrations`
- `https://docs.gitlab.com/development/migration_style_guide/#how-long-a-migration-should-take`
- `https://docs.gitlab.com/development/migration_style_guide/#reversibility`
- `https://docs.gitlab.com/development/migration_style_guide/#milestone`
- `https://docs.gitlab.com/development/database/partitioning/`
- `https://docs.gitlab.com/development/database/avoiding_downtime_in_migrations/#dropping-tables`
- `https://docs.gitlab.com/development/database/deleting_migrations/#how-to-disable-a-data-migration`
- `https://docs.gitlab.com/development/database/foreign_keys/`
- `https://docs.gitlab.com/development/database/loose_foreign_keys/`
- `https://docs.gitlab.com/development/database/large_tables_limitations/#external-storage`
- `https://docs.gitlab.com/development/database/large_tables_limitations/#table-partitioning`
- `https://docs.gitlab.com/development/database/large_tables_limitations/#requesting-an-exception`
- `https://docs.gitlab.com/development/database/database_growth_control/data_retention_policy/`

## Finding rules

- Precision first. An inaccurate finding is worse than a missed one.
- One finding per migration or per root cause.
- Each finding names the migration or file that runs the change, and the cost
  it causes: a slow migration, a lock, a failed deploy, lost data or a table
  that outgrows its limits.
- Explain the impact of not fixing each finding in `if_we_dont`. Say what
  fails or slows down, which deploys, instances or users it affects, and when:
  at deploy, at the next release, or as the table grows.
- Never claim which index a query uses, or how fast it runs, from a CI plan or
  a local GDK plan.
- Mark an index suggestion as untested, and add the plan that proves it.
- Mark a finding as blocking only when the MR cannot merge without the fix or
  the missing artifact.
- Skip style comments and anything that is not about the database.
