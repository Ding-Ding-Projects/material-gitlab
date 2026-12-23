# Gitlab::Database::UpgradeEstimate

Estimates, before an upgrade, how long the index builds of the pending database
migrations take on a self-managed GitLab instance.

The gem has no Rails dependency, so that the estimate can also run outside a GitLab
installation. It reads catalog columns that exist from PostgreSQL 17, so it needs
PostgreSQL 17 or later.

## Migration classifier

`MigrationClassifier.new(path).classify` reads one migration file as a syntax tree, without loading or running it,
and returns its manifest entry as a hash. It raises `MigrationClassifier::Error` for a file that is outside
`db/migrate` and `db/post_migrate`, and `ParseError` for a file that is not valid Ruby or has no class.

The entry has `version`, `name`, `kind`, `milestone`, `gitlab_schema`, and:

- `creates_tables`: the tables that `create_table` adds.
- `adds_columns`: `table`, `column` and `type` of each `add_column`, and of each reference on an existing table
  (`add_reference`, `t.references` in `change_table`): `<name>_id`, and `<name>_type` when it is polymorphic.
- `index_operations`: one for each index that `add_concurrent_index`, `add_concurrent_partitioned_index`,
  `add_index` or a reference builds. A value that the tree does not show, such as a table in a variable, gives
  `resolved: false`.

A reference (`add_reference`, `add_belongs_to`, `t.references`, `t.belongs_to`) has an index on `<name>_id`, and on
`<name>_type` before it when it is `polymorphic`, unless it has `index: false`. Its index gets the options in
`index:`. A `t.references` or `t.belongs_to` call with several names, such as `t.references :author, :reviewer`,
gives an operation for each name.

`t.index`, `t.references` and `t.belongs_to` inside `create_table` and `change_table` are index operations
with the helper `t.index`, `t.references` or `t.belongs_to`, whatever the name of the block variable. So is a
column with `index:` (`t.bigint :id, index: true`), with the helper `t.bigint` and so on. Any `t.<type>` call counts, but `t.remove`, `t.remove_references`,
`t.change` and the like with `index:` build no index and do not. An index on a
table that the same migration creates is also an operation. Whether it costs anything is left to the estimator,
because the table can be older than the migration.

Without `name:`, the index gets the name that Rails gives it in `ActiveRecord::Migration[6.1]`. A reference on an
existing table (`add_reference`, `t.references` in `change_table`) gets `idx_on_<name>_id_<hash>` when
`index_<table>_on_<name>_id` is longer than 62 bytes. Rails refuses such a name in `create_table`.

This gem is in development. The plan and the status are in
[epic 25405](https://gitlab.com/groups/gitlab-org/-/epics/25405).

## Development

```shell
cd gems/gitlab-database-upgrade_estimate
bundle install
bundle exec rspec
bundle exec rubocop
```

The specs drop tables, so they only run against a database whose name starts with `ue_spec`.
Create one and point `PGDATABASE` at it, for example `createdb ue_spec_test`.
