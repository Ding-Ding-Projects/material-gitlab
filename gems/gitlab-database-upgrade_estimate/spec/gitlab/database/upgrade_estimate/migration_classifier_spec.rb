# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier do
  let(:root) { Dir.mktmpdir }
  let(:directory) { "post_migrate" }
  let(:path) { File.join(root, "db", directory, "20260101000001_add_index.rb") }

  before do
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, source)
  end

  after do
    FileUtils.remove_entry(root)
  end

  describe "#classify" do
    subject(:entry) { described_class.new(path).classify }

    context "with a post-deployment migration" do
      let(:source) do
        <<~RUBY
          class AddIndex < Gitlab::Database::Migration[2.3]
            milestone '19.8'
            restrict_gitlab_migration gitlab_schema: :gitlab_ci

            def up
              execute('SELECT 1')
              add_index :users, :name
              add_concurrent_partitioned_index :p_ci_builds, :user_id, name: 'p_ci_builds_user_id_idx'
              add_ci_builds_index
            end

            def down; end

            private

            def add_ci_builds_index
              add_concurrent_index :ci_builds, :project_id, name: 'index_ci_builds_on_project_id'
            end
          end
        RUBY
      end

      it "returns the entry of the migration" do
        expect(entry.except(:index_operations)).to eq(
          version: "20260101000001",
          name: "AddIndex",
          kind: "post_deploy",
          milestone: "19.8",
          gitlab_schema: "gitlab_ci",
          creates_tables: [],
          adds_columns: []
        )
      end

      it "has one index operation for each call of an index helper" do
        expect(entry[:index_operations]).to eq([
          {
            helper: "add_index", table: "users", index_name: "index_users_on_name", columns: %w[name],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          },
          {
            helper: "add_concurrent_partitioned_index", table: "p_ci_builds",
            index_name: "p_ci_builds_user_id_idx", columns: %w[user_id],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          },
          {
            helper: "add_concurrent_index", table: "ci_builds", index_name: "index_ci_builds_on_project_id",
            columns: %w[project_id],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          }
        ])
      end
    end

    context "with a migration that creates a table, adds a column and a reference" do
      let(:directory) { "migrate" }
      let(:source) do
        <<~RUBY
          class AddReviews < Gitlab::Database::Migration[2.3]
            milestone '19.8'

            def up
              create_table :reviews, if_not_exists: true do |t|
                t.references :project, null: false
                t.index :name, unique: true
                t.bigint :organization_id, index: true
              end

              add_column :users, :reviews_count, :bigint, default: 0
              add_reference :users, :organization, index: { name: 'index_users_on_org' }
              change_table(:posts) { |t| t.references :author, :reviewer }
              add_column :users, :unreadable, unreadable_type
            end

            def down; end
          end
        RUBY
      end

      it "has the table and the columns that the migration adds, also those of a reference on a table" do
        expect(entry).to include(
          creates_tables: %w[reviews],
          adds_columns: [
            { table: "users", column: "reviews_count", type: "bigint" },
            { table: "users", column: "organization_id", type: "bigint" },
            { table: "posts", column: "author_id", type: "bigint" },
            { table: "posts", column: "reviewer_id", type: "bigint" }
          ]
        )
      end

      it "has an index operation for each index, also on the new table" do
        expect(entry[:index_operations].map { |operation| operation.values_at(:helper, :table, :index_name, :columns) })
          .to eq([
            ["t.references", "reviews", "index_reviews_on_project_id", %w[project_id]],
            ["t.index", "reviews", "index_reviews_on_name", %w[name]],
            ["t.bigint", "reviews", "index_reviews_on_organization_id", %w[organization_id]],
            ["add_reference", "users", "index_users_on_org", %w[organization_id]],
            ["t.references", "posts", "index_posts_on_author_id", %w[author_id]],
            ["t.references", "posts", "index_posts_on_reviewer_id", %w[reviewer_id]]
          ])
      end
    end

    context "with a table and a column that the migration does not name" do
      let(:directory) { "migrate" }
      let(:source) do
        <<~RUBY
          class AddReviews < Gitlab::Database::Migration[2.3]
            def up
              %i[a b].each { |name| create_table(name) { |t| t.index :id } }
              add_column :users, name, :text
            end
          end
        RUBY
      end

      it "leaves them out, and has the index operations without a table" do
        expect(entry).to include(creates_tables: [], adds_columns: [])
        expect(entry[:index_operations]).to match([a_hash_including(table: nil, resolved: false)])
      end
    end

    context "with a call of the block variable that removes or changes a column and has index:" do
      let(:directory) { "migrate" }
      let(:source) do
        <<~RUBY
          class ChangeUsers < Gitlab::Database::Migration[2.3]
            def change
              change_table(:users) do |t|
                t.remove_references :org, index: true
                t.remove_belongs_to :team, index: true
                t.remove :legacy_id, index: true
                t.change :org_id, :bigint, index: true
                t.datetime_with_timezone :seen_at, index: true
                t.timestamptz :left_at, index: true
                t.int4range :span, index: true
              end
            end
          end
        RUBY
      end

      it "has the index operations of the columns that the migration adds, also of a type that is not common" do
        expect(entry[:index_operations].map { |operation| operation.values_at(:helper, :index_name) })
          .to eq([
            ["t.datetime_with_timezone", "index_users_on_seen_at"],
            ["t.timestamptz", "index_users_on_left_at"],
            ["t.int4range", "index_users_on_span"]
          ])
      end
    end

    context "with a constraint call of the block variable that has index:" do
      let(:directory) { "migrate" }
      let(:source) do
        <<~RUBY
          class AddConstraints < Gitlab::Database::Migration[2.3]
            def change
              change_table :users do |t|
                t.bigint :org_id, index: true
                t.foreign_key :organizations, column: :org_id, index: true
                t.check_constraint "org_id > 0", name: "check_org_id", index: true
                t.remove_check_constraint :check_old, index: true
              end
            end
          end
        RUBY
      end

      it "has only the index operation of the column" do
        expect(entry[:index_operations].map { |operation| operation.fetch(:helper) }).to eq(["t.bigint"])
      end
    end

    context "with a constraint or check call of the block variable that has index:" do
      let(:directory) { "migrate" }
      let(:source) do
        <<~RUBY
          class CheckConstraints < Gitlab::Database::Migration[2.3]
            def change
              change_table :users do |t|
                t.bigint :org_id, index: true
                t.column_exists?(:org_id, index: true)
                t.index_exists?(:org_id, index: true)
                t.foreign_key_exists?(:organizations, index: true)
                t.check_constraint_exists?(name: "check_org_id", index: true)
                t.validate_check_constraint name: "check_org_id", index: true
                t.unique_constraint :org_id, name: "unique_org_id", index: true
                t.remove_unique_constraint :org_id, name: "unique_org_id", index: true
                t.exclusion_constraint "org_id WITH =", using: :btree, name: "exclude_org_id", index: true
                t.remove_exclusion_constraint name: "exclude_org_id", index: true
              end
            end
          end
        RUBY
      end

      it "has only the index operation of the column" do
        expect(entry[:index_operations].map { |operation| operation.fetch(:helper) }).to eq(["t.bigint"])
      end
    end

    context "with a regular migration without milestone and schema" do
      let(:directory) { "migrate" }
      let(:source) { "class AddIndex < Gitlab::Database::Migration[2.3]\nend\n" }

      it "has no milestone, no schema and no index operation" do
        expect(entry).to include(
          kind: "regular", milestone: nil, gitlab_schema: nil,
          creates_tables: [], adds_columns: [], index_operations: []
        )
      end
    end

    context "with a class in a namespace" do
      let(:source) { "class Namespace::AddIndex < Gitlab::Database::Migration[2.3]\nend\n" }

      it "has the full class name" do
        expect(entry).to include(name: "Namespace::AddIndex")
      end
    end

    context "with two classes" do
      let(:source) { "class AddIndex\n  milestone '19.8'\nend\n\nclass Other\n  milestone '19.9'\nend\n" }

      it "reads the first class" do
        expect(entry).to include(name: "AddIndex", milestone: "19.8")
      end
    end

    context "with a rescue in the class body" do
      let(:source) { "class AddIndex\n  milestone '19.8'\nrescue StandardError\n  nil\nend\n" }

      it "reads the class body" do
        expect(entry).to include(name: "AddIndex", milestone: "19.8")
      end
    end

    context "with a file name without a version" do
      let(:path) { File.join(root, "db", "migrate", "add_index_2.rb") }
      let(:source) { "class AddIndex\nend\n" }

      it "has no version" do
        expect(entry).to include(version: nil, kind: "regular")
      end
    end

    context "when the file is outside the migration directories" do
      let(:path) { File.join(root, "lib", "20260101000001_add_index.rb") }
      let(:source) { "class AddIndex\nend\n" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(an_instance_of(described_class::Error))
          .with_message("#{path}: not in a `migrate` or `post_migrate` directory")
      end
    end

    context "when the file is not valid Ruby" do
      let(:source) { "class AddIndex\n  TABLE = )\nend\n" }

      it "raises an error that names the file and the line" do
        expect { entry }.to raise_error(described_class::ParseError, /\A#{Regexp.escape(path)}:2: /)
      end

      it "raises an error that is a classifier error" do
        expect { entry }.to raise_error(described_class::Error)
      end
    end

    context "when the file has no class" do
      let(:source) { "add_index :users, :name\n" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(described_class::ParseError, "#{path}: no migration class found")
      end
    end

    context "when the file does not exist" do
      subject(:entry) { described_class.new(File.join(root, "missing.rb")).classify }

      let(:source) { "" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(an_instance_of(described_class::Error))
          .with_message(/No such file.*missing\.rb/)
      end
    end
  end
end
