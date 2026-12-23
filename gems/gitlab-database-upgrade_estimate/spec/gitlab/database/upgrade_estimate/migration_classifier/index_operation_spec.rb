# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier::IndexOperation do
  let(:classifier) { Gitlab::Database::UpgradeEstimate::MigrationClassifier }
  let(:directory) { Dir.mktmpdir }
  let(:path) { File.join(directory, "20260101000001_add_index.rb") }
  let(:source) { classifier::Source.new(path) }

  let(:migration) do
    <<~'RUBY'
      class AddIndex < Gitlab::Database::Migration[2.3]
        TABLE = :ci_builds
        INDEX = "index_#{TABLE}_on_project_id_and_id"
        CONDITION = <<~SQL.squish
          project_id IS NOT NULL
            AND status = 2
        SQL
        OPTIONS = { unique: true, include: :color }.freeze
      end
    RUBY
  end

  before do
    File.write(path, migration)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  def operation(code, conditional: false, table: nil, created: false)
    node = Prism.parse(code).value.statements.body.first
    table &&= Prism.parse(table).value.statements.body.first
    call = classifier::CallWalker::HelperCall.new(node, conditional, table, created)

    described_class.new(source, call)
  end

  def operation_hash(...)
    operation(...).to_h
  end

  def operations(code, table:)
    node = Prism.parse(code).value.statements.body.first
    table = Prism.parse(table).value.statements.body.first
    call = classifier::CallWalker::HelperCall.new(node, false, table, false)

    described_class.for_call(source, call)
  end

  def operation_hashes(...)
    operations(...).map(&:to_h)
  end

  def index_operation(**attributes)
    {
      helper: "add_concurrent_index", expression: false, using: "btree", opclass: nil, unique: false, where: nil,
      include: [], resolved: true, conditional: false
    }.merge(attributes)
  end

  describe "#to_h" do
    it "reads the table, the columns, the name and the condition from constants of the class" do
      expect(operation_hash("add_concurrent_index TABLE, [:project_id, :id], name: INDEX, where: CONDITION")).to eq(
        index_operation(
          table: "ci_builds",
          index_name: "index_ci_builds_on_project_id_and_id",
          columns: %w[project_id id],
          where: "project_id IS NOT NULL AND status = 2"
        )
      )
    end

    it "gives an index without a name the default name of Rails" do
      call = "add_concurrent_index :users, [:organization_id, :username], unique: true, name: nil"

      expect(operation_hash(call)).to eq(
        index_operation(
          table: "users",
          index_name: "index_users_on_organization_id_and_username",
          columns: %w[organization_id username],
          unique: true
        )
      )
    end

    it "marks a column string that is not a column name as an expression" do
      expect(operation_hash("add_index :topics, 'organization_id, lower(slug)'")).to eq(
        index_operation(
          helper: "add_index",
          table: "topics",
          index_name: "index_topics_on_organization_id_lower_slug",
          columns: ["organization_id, lower(slug)"],
          expression: true
        )
      )
    end

    it "marks only a string as an expression" do
      expect(
        [operation_hash("add_index :users, 'name DESC'"), operation_hash("add_index :users, ['lower(name)']")]
      ).to match([a_hash_including(expression: true), a_hash_including(expression: false)])
    end

    it "gives a partitioned index no default name" do
      expect(operation_hash("add_concurrent_partitioned_index :p_ci_builds, :user_id")).to eq(
        index_operation(
          helper: "add_concurrent_partitioned_index", table: "p_ci_builds", index_name: nil, columns: %w[user_id]
        )
      )
    end

    it "reads the method and the operator class of an index that is not btree" do
      code = "add_concurrent_index :issues, :title, name: 'index_a', using: :gin, opclass: { title: :gin_trgm_ops }"

      expect(operation_hash(code)).to eq(
        index_operation(
          table: "issues", index_name: "index_a", columns: %w[title], using: "gin",
          opclass: { "title" => "gin_trgm_ops" }
        )
      )
    end

    it "reads options from a constant passed with `**`" do
      expect(operation_hash("add_concurrent_index :labels, :title, name: 'index_a', **OPTIONS")).to eq(
        index_operation(table: "labels", index_name: "index_a", columns: %w[title], unique: true, include: %w[color])
      )
    end

    it "reads the method in lower case, and btree for `nil`" do
      expect(
        [operation_hash("add_index :users, :id, using: 'BTREE'"), operation_hash("add_index :users, :id, using: nil")]
      ).to all(include(using: "btree", resolved: true))
    end

    it "strips the condition" do
      expect(operation_hash("add_concurrent_index :users, :id, where: \" id > 1\n\"")).to include(where: "id > 1")
    end

    it "keeps the conditional mark of the call" do
      expect(operation_hash("add_concurrent_index :users, :id", conditional: true)).to include(conditional: true)
    end

    it "is resolved without a name it can read" do
      expect(operation_hash("add_concurrent_index :users, :id, name: index_name")).to eq(
        index_operation(table: "users", index_name: nil, columns: %w[id])
      )
    end

    it "is not resolved without a table it can read" do
      expect(operation_hash("add_concurrent_index table_name, :id")).to eq(
        index_operation(table: nil, index_name: nil, columns: %w[id], resolved: false)
      )
    end

    it "is not resolved without columns it can read" do
      expect(operation_hash("add_concurrent_index :users, columns, name: 'index_a'")).to eq(
        index_operation(table: "users", index_name: "index_a", columns: [], resolved: false)
      )
    end

    it "is not resolved without columns" do
      expect([operation_hash("add_index :users"), operation_hash("add_index :users, []")]).to all(
        eq(index_operation(helper: "add_index", table: "users", index_name: nil, columns: [], resolved: false))
      )
    end

    it "is not resolved with a table or a column that is not a name" do
      expect(
        [operation_hash("add_index 1, :id"), operation_hash("add_index :users, [:id, 1]")]
      ).to match([
        a_hash_including(table: nil, columns: %w[id], resolved: false),
        a_hash_including(table: "users", columns: [], resolved: false)
      ])
    end

    %w[using opclass unique where include].each do |option|
      it "is not resolved with a `#{option}` it cannot read" do
        expect(operation_hash("add_concurrent_index :users, :id, name: 'index_a', #{option}: value")).to eq(
          index_operation(table: "users", index_name: "index_a", columns: %w[id], resolved: false)
        )
      end
    end

    it "is not resolved with options it cannot read" do
      expect(operation_hash("add_concurrent_index :users, :id, **options")).to eq(
        index_operation(table: "users", index_name: nil, columns: %w[id], resolved: false)
      )
    end
  end

  describe "of `t.index`" do
    it "is on the table of the block, and has the default name of Rails" do
      expect(operation_hash("t.index [:project_id, :id], unique: true", table: ":reviews")).to eq(
        index_operation(
          helper: "t.index", table: "reviews", index_name: "index_reviews_on_project_id_and_id",
          columns: %w[project_id id], unique: true
        )
      )
    end

    it "is not resolved with a table it cannot read" do
      expect(operation_hash("t.index :id", table: "name")).to eq(
        index_operation(helper: "t.index", table: nil, index_name: nil, columns: %w[id], resolved: false)
      )
    end
  end

  describe "of a reference" do
    def reference(table: "users", index_name: "index_users_on_organization_id", columns: %w[organization_id], **rest)
      index_operation(helper: "add_reference", table: table, index_name: index_name, columns: columns, **rest)
    end

    it "is on the column with the suffix `_id`, and has the default name of Rails" do
      expect(operation_hash("add_reference :users, :organization")).to eq(reference)
    end

    it "has no index with `index: false`" do
      expect(operation("add_reference :users, :organization, index: false").index?).to be(false)
    end

    it "has no index with `index: nil`" do
      expect(operation("add_reference :users, :organization, index: nil").index?).to be(false)
    end

    it "has no index with `index: false` when the reference or `polymorphic:` cannot be read" do
      expect(
        [operation("add_reference :users, ref_name, index: false"),
          operation("add_reference :users, :owner, polymorphic: value, index: false")]
      ).to all(have_attributes(index?: false))
    end

    it "keeps the name and the readable options of an `index:` hash with a value that cannot be read" do
      expect(operation_hash("add_reference :users, :org, index: { name: 'idx', unique: true, where: condition }"))
        .to eq(reference(index_name: "idx", columns: %w[org_id], unique: true, resolved: false))
    end

    it "has an index with `index: true`, and without `index:`" do
      expect([operation("add_reference :users, :organization, index: true"), operation("add_reference :users, :a")])
        .to all(have_attributes(index?: true))
    end

    it "reads the options of the index from `index:`" do
      call = "add_reference :users, :organization, index: { unique: true, where: 'a = 1', name: 'idx' }"

      expect(operation_hash(call)).to eq(reference(index_name: "idx", unique: true, where: "a = 1"))
    end

    it "does not read the options of the column as options of the index" do
      expect(operation_hash("add_reference :users, :organization, null: false, unique: true, foreign_key: true"))
        .to eq(reference)
    end

    it "is on the type column first, and has the name without `_id`, when it is polymorphic" do
      expect(operation_hash("add_reference :users, :owner, polymorphic: true")).to eq(
        reference(index_name: "index_users_on_owner", columns: %w[owner_type owner_id])
      )
    end

    it "is polymorphic with options of the type column" do
      expect(operation_hash("add_reference :users, :owner, polymorphic: { null: true }")).to eq(
        reference(index_name: "index_users_on_owner", columns: %w[owner_type owner_id])
      )
    end

    it "is not polymorphic with `polymorphic: false`" do
      expect(operation_hash("add_reference :users, :owner, polymorphic: false")).to eq(
        reference(index_name: "index_users_on_owner_id", columns: %w[owner_id])
      )
    end

    it "is the same for `add_belongs_to`, `t.references` and `t.belongs_to`" do
      expect(
        [operation_hash("add_belongs_to :users, :organization"),
          operation_hash("t.references :organization", table: ":users"),
          operation_hash("t.belongs_to :organization", table: ":users")]
      ).to eq([
        reference(helper: "add_belongs_to"), reference(helper: "t.references"), reference(helper: "t.belongs_to")
      ])
    end

    it "is not resolved with options it cannot read" do
      expect(operation_hash("add_reference :users, :owner, **options")).to eq(
        reference(index_name: nil, columns: [], resolved: false)
      )
    end

    it "is not resolved with a reference it cannot read" do
      expect(operation_hash("add_reference :users, name")).to eq(
        reference(index_name: nil, columns: [], resolved: false)
      )
    end

    it "is not resolved with a `polymorphic:` it cannot read" do
      expect(operation_hash("add_reference :users, :owner, polymorphic: value")).to eq(
        reference(index_name: nil, columns: [], resolved: false)
      )
    end

    it "has an index that is not resolved with an `index:` it cannot read" do
      expect(operation("add_reference :users, :owner, index: value").index?).to be(true)
    end

    it "is not resolved with an `index:` it cannot read" do
      expect(operation_hash("add_reference :users, :owner, index: value")).to eq(
        reference(index_name: nil, columns: %w[owner_id], resolved: false)
      )
    end

    context "with several names" do
      it "has an operation for each name, with the options of the call" do
        expect(operation_hashes("t.references :organization, :group, index: { unique: true }", table: ":users"))
          .to eq([
            reference(helper: "t.references", unique: true),
            reference(
              helper: "t.references", index_name: "index_users_on_group_id", columns: %w[group_id], unique: true
            )
          ])
      end

      it "has an operation for each name without options, and for `t.belongs_to`" do
        expect(operation_hashes("t.belongs_to :organization, :group", table: ":users")).to eq([
          reference(helper: "t.belongs_to"),
          reference(helper: "t.belongs_to", index_name: "index_users_on_group_id", columns: %w[group_id])
        ])
      end

      it "has no index for any name with `index: false`" do
        expect(operations("t.references :organization, :group, index: false", table: ":users"))
          .to match([have_attributes(index?: false), have_attributes(index?: false)])
      end

      it "has one operation for a call with one name, or an index helper" do
        expect(
          [operation_hashes("t.references :organization, null: false", table: ":users").size,
            operation_hashes("t.index :name, :other", table: ":users").size]
        ).to eq([1, 1])
      end
    end

    context "with a long name" do
      def reference_name
        "a_reference_with_a_really_quite_long_name_for_the_probe_x"
      end

      it "gets the name with the hash of Rails 8.0 from `add_reference`" do
        # The name that Rails 8.0 gave to this reference on the table `zz_probe`.
        expect(operation_hash("add_reference :zz_probe, :#{reference_name}")).to include(
          index_name: "idx_on_a_reference_with_a_really_quite_long_name_fo_3ed42af4e3", resolved: true
        )
      end

      it "keeps a name of 62 bytes, and gives a name of 63 bytes and longer the hash" do
        # The names that Rails 8.0 gave to `add_reference table, :project` on tables of 42, 43 and 44 characters.
        names = [42, 43, 44].map { |size| operation_hash("add_reference :#{'t' * size}, :project")[:index_name] }

        expect(names).to eq([
          "index_#{'t' * 42}_on_project_id", "idx_on_project_id_db0030eb38", "idx_on_project_id_a75f4c9497"
        ])
      end

      it "gets the name with the hash from `t.references` in `change_table`" do
        expect(operation_hash("t.references :#{reference_name}", table: ":zz_probe")).to include(
          index_name: "idx_on_a_reference_with_a_really_quite_long_name_fo_3ed42af4e3"
        )
      end

      it "keeps the long name, which Rails refuses, from `t.references` in `create_table`" do
        expect(operation_hash("t.references :#{reference_name}", table: ":zz_probe", created: true)).to include(
          index_name: "index_zz_probe_on_#{reference_name}_id"
        )
      end
    end
  end

  describe "of a column with `index:`" do
    def column(helper:, index_name: "index_reviews_on_project_id", columns: %w[project_id], **rest)
      index_operation(helper: helper, table: "reviews", index_name: index_name, columns: columns, **rest)
    end

    it "is on the column, and has the default name of Rails" do
      expect(operation_hash("t.bigint :project_id, null: false, index: true", table: ":reviews"))
        .to eq(column(helper: "t.bigint"))
    end

    it "reads the options of the index from `index:`" do
      expect(operation_hash("t.text :slug, index: { unique: true, name: 'idx_slug' }", table: ":reviews")).to eq(
        column(helper: "t.text", index_name: "idx_slug", columns: %w[slug], unique: true)
      )
    end

    it "is on the first argument of `t.column`, which has the type after it" do
      expect(operation_hash("t.column :slug, :text, index: true", table: ":reviews")).to eq(
        column(helper: "t.column", index_name: "index_reviews_on_slug", columns: %w[slug])
      )
    end

    it "has no index with `index: false` or `index: nil`" do
      expect(
        [operation("t.integer :count, index: false", table: ":reviews"),
          operation("t.integer :count, index: nil", table: ":reviews")]
      ).to all(have_attributes(index?: false))
    end

    it "has no index with `index: false` when the name cannot be read" do
      expect(operation("t.integer column_name, index: false", table: ":reviews").index?).to be(false)
    end

    it "is an operation that is not resolved for a method with only options, such as `t.timestamps`" do
      timestamps = operation("t.timestamps index: true", table: ":reviews")

      expect(timestamps).to have_attributes(index?: true)
      expect(timestamps.to_h).to include(columns: [], index_name: nil, resolved: false)
    end

    it "has an index with `index: true`" do
      expect(operation("t.integer :count, index: true", table: ":reviews").index?).to be(true)
    end

    it "is not resolved with several columns, or an `index:` it cannot read, or options it cannot read" do
      expect(
        [operation_hash("t.integer :a, :b, index: true", table: ":reviews"),
          operation_hash("t.integer :a, index: value", table: ":reviews"),
          operation_hash("t.integer :a, **options, index: true", table: ":reviews")]
      ).to match([
        a_hash_including(columns: [], resolved: false),
        a_hash_including(columns: %w[a], resolved: false),
        a_hash_including(resolved: false)
      ])
    end
  end

  describe "#added_columns" do
    def added_columns(code, **options)
      operation(code, **options).added_columns
    end

    it "is `<name>_id` as a bigint for a reference" do
      expect(added_columns("add_reference :users, :organization")).to eq(
        [{ table: "users", column: "organization_id", type: "bigint" }]
      )
    end

    it "has the type that `type:` gives, and for `add_belongs_to`" do
      expect(added_columns("add_belongs_to :users, :organization, type: :uuid", table: nil)).to eq(
        [{ table: "users", column: "organization_id", type: "uuid" }]
      )
    end

    it "has `<name>_type` as a string before `<name>_id` for a polymorphic reference" do
      expect(added_columns("add_reference :users, :owner, polymorphic: true")).to eq([
        { table: "users", column: "owner_type", type: "string" },
        { table: "users", column: "owner_id", type: "bigint" }
      ])
    end

    it "has the column also with `index: false`" do
      expect(added_columns("add_reference :users, :organization, index: false").size).to eq(1)
    end

    it "is the column of `t.references` in `change_table`, and none in `create_table`" do
      expect(added_columns("t.references :organization", table: ":users")).to eq(
        [{ table: "users", column: "organization_id", type: "bigint" }]
      )
      expect(added_columns("t.references :organization", table: ":users", created: true)).to eq([])
    end

    it "is empty for a call that is not a reference" do
      expect(added_columns("add_index :users, :name")).to eq([])
    end

    it "is empty with a table, a name, a `type:` or options it cannot read" do
      expect(
        [added_columns("add_reference table, :organization"), added_columns("add_reference :users, name"),
          added_columns("add_reference :users, :organization, type: type"),
          added_columns("add_reference :users, :organization, **options")]
      ).to all(eq([]))
    end
  end
end
