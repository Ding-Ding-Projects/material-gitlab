---
stage: Data Access
group: Database Frameworks
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Query performance guidelines
---

This document describes various guidelines to follow when optimizing SQL queries.

When you are optimizing your SQL queries, there are two dimensions to pay attention to:

1. The query execution time. This is paramount as it reflects how the user experiences GitLab.
1. The query plan. Optimizing the query plan is important in allowing queries to independently scale over time. Realizing that an index keeps a query performing well as the table grows before the query degrades is an example of why we analyze these plans.

When the planner mis-estimates an `IN (...)` predicate and chooses a sequential scan over an index scan, see
[Forcing index seeks with LATERAL joins](lateral_planner_fence.md) for a rewrite that forces one index seek per value.

## Timing guidelines for queries

| Query Type                                | Maximum Query Time | Notes                                                                                                                                                                                                                                                                                                                      |
|-------------------------------------------|--------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| General queries                           | `100ms`            | This is not a hard limit, but if a query is getting above it, it is important to spend time understanding why it can or cannot be optimized.                                                                                                                                                                               |
| Queries in a migration                    | `100ms`            | This is different than the total [migration time](../migration_style_guide.md#how-long-a-migration-should-take).                                                                                                                                                                                                           |
| Concurrent operations in a migration      | `5min`             | Concurrent operations do not block the database, but they block the GitLab update. This includes operations such as `add_concurrent_index`, `add_concurrent_foreign_key`, and validate constraint (for example, adding text limit via `add_text_limit`).                                                                                                                                               |
| Concurrent operations in a post migration | `20min`            | Concurrent operations do not block the database, but they block the GitLab post update process. This includes operations such as `add_concurrent_index`, `add_concurrent_foreign_key`, and validate constraint (for example, adding text limit via `add_text_limit`). If index creation exceeds 20 minutes, consider [async index creation](adding_database_indexes.md#create-indexes-asynchronously). |
| Background migrations                     | `1s`               |                                                                                                                                                                                                                                                                                                                            |
| Service Ping                              | `1s`               | See the [Metrics Instrumentation docs](../internal_analytics/metrics/metrics_instrumentation.md#database-metrics) for more details.                                                                                                                                                                                                                                                |

- For general queries and queries in a migration, compare the warm execution time on Database Lab with the `100ms` guideline.
  For more information, see [Timings from Database Lab](#timings-from-database-lab).
- For background migrations and Service Ping, use a [cold cache](#cold-and-warm-cache).
- When working with batched queries, change the range and batch size to see how it affects the query timing and caching.
- If an existing query is not performing well, make an effort to improve it. If it is too complex or would stall development, create a follow-up so it can be addressed in a timely manner. You can always ask the database reviewer or maintainer for help and guidance.

## Cold and warm cache

PostgreSQL caches data pages in shared buffers. With a cold cache, PostgreSQL must
read pages from the operating system cache or from disk. With a warm cache,
PostgreSQL can reuse pages from a previous run.

When analyzing an [`EXPLAIN` plan](understanding_explain_plans.md), you can see
the difference not only in the timing, but by looking at the output for `Buffers`
by running your explain with `EXPLAIN(analyze, buffers)`. [Database Lab](understanding_explain_plans.md#database-lab-engine)
automatically includes these options.

If all the pages are in shared buffers, you see only `shared hits`.

For example, using [Database Lab](database_lab.md):

```plaintext
Shared buffers:
  - hits: 36467 (~284.90 MiB) from the buffer pool
  - reads: 0 from the OS file cache, including disk I/O
```

Or in the explain plan from `psql`:

```sql
Buffers: shared hit=7323
```

If PostgreSQL has to load any pages into shared buffers, you also see `reads`.

Using [Database Lab](database_lab.md):

```plaintext
Shared buffers:
  - hits: 17204 (~134.40 MiB) from the buffer pool
  - reads: 15229 (~119.00 MiB) from the OS file cache, including disk I/O
```

In `psql`:

```sql
Buffers: shared hit=7202 read=121
```

Timings from the GDK or from another seeded local database are a best case.
The local tables are smaller, the data distribution is different, and the cache is often warm.
Use local timings only when you can't access Database Lab, and ask a database reviewer to run the query in Database Lab.

A Database Lab clone is also a best case for a statement that reads dead index entries, for example a later batch of a batched delete.
On the primary database, PostgreSQL can't mark those entries dead while an older snapshot can still see the deleted rows, including queries on replicas when `hot_standby_feedback` is on. On the clone, no other transaction holds a snapshot.

### Timings from Database Lab

The first run on a Database Lab clone can be slow because the clone has to fetch data.
For queries subject to the `100ms` guideline, run the same `explain` command twice in a row on the same clone.
Use the second (warm) run even if the plan still shows many `read` buffers.
For example, the query might read more data than the cache can hold.

Use `execution` in Database Lab or `Execution Time` in `psql`.
The `Time` value in Database Lab includes planning time, which can exceed execution time for a small query.

The same query can take twice as long on GitLab.com as on a warm clone, but the ratio varies by query.
For this reason, use half the `100ms` guideline as a prompt to investigate, not as a performance limit.

When you review a query subject to the `100ms` guideline:

- If the merge request shows only a first run or doesn't identify the run, ask for a repeated run with buffer and row counts.
- If the warm execution time exceeds `50ms`, check the merge request description for an explanation of the work the query does.
  If the explanation is missing, ask the author why the query accesses that many shared buffers (hits plus reads)
  and how many rows it scans or filters out to produce the result.
- If the warm execution time exceeds `100ms`, flag the query for optimization even if the plan shows many reads.

To compare two versions of a query, run each version twice on the same clone.
Compare the execution times, total shared buffers, and row counts from the second run of each version.

## Slow list views and APIs

We often build filtered list views and APIs in GitLab which need to have many
different filter and sorting options. All these options are usually
encapsulated in finders and exposed by API/GraphQL arguments. While we have many possible
[pagination performance optimizations](pagination_performance_guidelines.md),
there is often no way to make all combinations of sorting and filtering performant.
Attempts to make many options performant might involve
[adding too many indexes](adding_database_indexes.md)
which sacrifices performance of our primary database. This is only justified
for common use cases and should not be considered as a way to make all
permutations of filter and sort performant. What this means practically is that
there will likely be filtered views and API requests that timeout when certain
sorting or filtering options are applied. We still allow them to be added by
teams where they benefit certain customers with specific combinations of
filtering/sorting, but we need to accept that they will timeout for some users.
