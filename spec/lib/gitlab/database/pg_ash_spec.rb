# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::PgAsh, feature_category: :database do
  describe '.install_sql' do
    it 'is plain SQL in one transaction', :aggregate_failures do
      sql = described_class.install_sql

      expect(sql).not_to match(/^\s*\\/)
      expect(sql.lines.count("begin;\n")).to eq(1)
      expect(sql.lines.count("commit;\n")).to eq(1)
      expect(sql.index("errcode = '25001'")).to be < sql.index("begin;\n")
    end
  end

  describe '.execute' do
    using RSpec::Parameterized::TableSyntax

    let(:connection) { ApplicationRecord.connection }
    let(:result) { instance_double(PG::Result) }
    let(:analyzers) do
      Gitlab::Database::QueryAnalyzer.instance.all_analyzers - [Database::PreventCrossJoins::Analyzer] +
        [Gitlab::Database::QueryAnalyzers::RestrictAllowedSchemas]
    end

    # Analyzers subscribe to `sql.active_record`, and `PreventCrossDatabaseModification` only tracks writes after a
    # `SAVEPOINT`.
    before do
      allow(connection).to receive(:execute).with(sql) do
        ActiveSupport::Notifications.instrument('sql.active_record', sql: sql, name: 'SQL', connection: connection)
        result
      end
    end

    def run_with_analyzers
      Database::PreventCrossJoins::Analyzer.with_suppressed do
        Gitlab::Database::QueryAnalyzer.instance.within(analyzers) do
          ApplicationRecord.transaction(requires_new: true) do
            connection.materialize_transactions
            yield
          end
        end
      end
    end

    where(:sql) do
      [
        'SELECT version FROM ash.config WHERE singleton',
        'UPDATE ash.config SET sample_interval = make_interval(secs => 1) WHERE singleton',
        'TRUNCATE ash.sample, ash.rollup_1m, ash.rollup_1h'
      ]
    end

    with_them do
      it 'runs a statement on a pg_ash table past the enabled query analyzers' do
        expect(run_with_analyzers { described_class.execute(connection, sql) }).to be(result)
      end

      it 'fails the query analyzers for the same statement run without it, since ash.* has no gitlab_schema' do
        expect { run_with_analyzers { connection.execute(sql) } }
          .to raise_error(Gitlab::Database::GitlabSchema::UnknownSchemaError)
      end
    end
  end
end
