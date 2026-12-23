# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier::CallWalker do
  subject(:calls) { walker.calls.map { |call| [call.name, call.conditional] } }

  let(:walker) { described_class.new(source) }

  let(:directory) { Dir.mktmpdir }
  let(:path) { File.join(directory, "20260101000001_add_index.rb") }
  let(:source) { Gitlab::Database::UpgradeEstimate::MigrationClassifier::Source.new(path) }

  before do
    File.write(path, migration)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  context "with `up` and `down`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
            with_lock_retries do
              helper_b :table
            end
          end

          def down
            helper_c
          end
        end
      RUBY
    end

    it "lists the calls of `up`, also those inside a block" do
      expect(calls).to eq([[:helper_a, false], [:helper_b, false], [:with_lock_retries, false]])
    end

    it "gives each call its arguments" do
      expect(walker.calls.map { |call| call.arguments.size }).to eq([0, 1, 0])
    end
  end

  context "with `up` and `change`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
          end

          def change
            helper_b
          end
        end
      RUBY
    end

    it "lists the calls of `change`, as Rails runs it" do
      expect(calls).to eq([[:helper_b, false]])
    end
  end

  context "with an empty `up`" do
    let(:migration) { "class AddIndex\n  def up; end\nend\n" }

    it "lists no call" do
      expect(calls).to be_empty
    end
  end

  context "without `up` and `change`" do
    let(:migration) { "class AddIndex\n  def down\n    helper_a\n  end\nend\n" }

    it "lists no call" do
      expect(calls).to be_empty
    end
  end

  context "with calls to methods of the class" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            first
            second
            third
          end

          def self.third
            helper_c
          end

          private

          def first
            helper_a
            second
          end

          private def second
            helper_b
            second
          end
        end
      RUBY
    end

    it "follows the methods, and a method that calls itself once" do
      expect(calls.map(&:first)).to eq(%i[helper_a helper_b helper_b third])
    end
  end

  context "with calls inside conditionals" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a unless Gitlab.jh?
            Gitlab.dev_or_test_env? && helper_b
            Gitlab.jh? || helper_c

            case Gitlab.version_info.major
            when 19 then helper_d
            else conditional_method
            end

            case Gitlab.version_info
            in { major: 19 } then helper_f
            end

            helper_g if Gitlab.jh?
            helper_h
          end

          def conditional_method
            helper_e
          end
        end
      RUBY
    end

    it "marks each one, also in a method that a conditional calls" do
      expect(calls).to eq([
        [:helper_a, true], [:helper_b, true], [:helper_c, true], [:helper_d, true], [:helper_e, true],
        [:helper_f, true], [:helper_g, true], [:helper_h, false]
      ])
    end
  end

  context "with calls after an early `return`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
            return if Gitlab.jh?

            helper_b
            with_lock_retries do
              helper_c
            end
            after_return
          end

          def after_return
            helper_d
          end
        end
      RUBY
    end

    it "marks each one, also inside a block and in a method of the class" do
      expect(calls).to eq([
        [:helper_a, false], [:helper_b, true], [:helper_c, true], [:with_lock_retries, true], [:helper_d, true]
      ])
    end
  end

  context "with a `return` inside a block and inside a method of the class" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            with_return
            helper_b
            each_batch do
              return unless Gitlab.jh?

              helper_c
            end
            helper_d
          end

          def with_return
            return if Gitlab.jh?

            helper_a
          end
        end
      RUBY
    end

    it "marks the calls after it in the block and after the block, but not after the method" do
      expect(calls).to eq([
        [:helper_a, true], [:helper_b, false], [:helper_c, true], [:each_batch, false], [:helper_d, true]
      ])
    end
  end

  context "with calls that have a receiver" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            self.helper_a
            Other.helper_b
            connection.execute(helper_c)
          end
        end
      RUBY
    end

    it "lists the calls on `self`, and the calls without a receiver around the others" do
      expect(calls.map(&:first)).to eq(%i[helper_a connection helper_c])
    end
  end

  context "with a method of the class that overrides an index helper" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            add_concurrent_index :users, :name
          end

          def add_concurrent_index(*)
            super
          end
        end
      RUBY
    end

    it "lists the call of the helper" do
      expect(calls).to eq([[:add_concurrent_index, false]])
    end
  end

  context "with calls on the block variable of `create_table` and `change_table`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |table|
              table.references :project
              table.index :name
              table.text :body
            end

            change_table(:users) do |t|
              t.belongs_to :organization
            end

            with_lock_retries do
              change_table :projects, bulk: true do |t|
                t.references :group if condition
              end
            end
          end
        end
      RUBY
    end

    it "lists them as helper calls named `t.<method>`, before the call that holds them" do
      expect(calls).to eq([
        [:"t.references", false], [:"t.index", false], [:create_table, false], [:"t.belongs_to", false],
        [:change_table, false], [:condition, true], [:"t.references", true], [:change_table, false],
        [:with_lock_retries, false]
      ])
    end

    it "gives them the table as their first argument" do
      expect(walker.calls.select { |call| call.name == :"t.index" }.map { |call| call.arguments.map(&:slice) })
        .to eq([[":reviews", ":name"]])
    end
  end

  context "with `self` as the receiver of `create_table` and `change_table`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            self.create_table(:reviews) { |t| t.index :name }
            self.change_table(:users) { |t| t.references :organization }
          end
        end
      RUBY
    end

    it "lists the calls on the block variable" do
      expect(calls).to eq([
        [:"t.index", false], [:create_table, false], [:"t.references", false], [:change_table, false]
      ])
    end
  end

  context "with calls on a variable that is not the block variable of a table" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |t|
              other.index :name
              t.index :name
            end

            t.index :name
            change_table :users, &block
            create_table :orders do
              t.references :user
            end
          end
        end
      RUBY
    end

    it "lists only the calls on the block variable inside its block" do
      expect(calls).to eq([
        [:other, false], [:"t.index", false], [:create_table, false], [:t, false], [:block, false],
        [:change_table, false], [:t, false], [:create_table, false]
      ])
    end
  end

  context "with a method of the class that holds a table block" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |t|
              add_indexes(t)
              t.index :name
            end
          end

          def add_indexes(table)
            table.references :project
          end
        end
      RUBY
    end

    it "does not list the call on a block variable that the method got as an argument" do
      expect(calls).to eq([[:"t.index", false], [:create_table, false]])
    end
  end

  context "with a block that has numbered or `it` parameters" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            [1].each { puts _1 }
            [2].each { puts it }
            create_table(:reviews) { it.index :name }
          end
        end
      RUBY
    end

    it "lists the calls without an error, and none on `it` as a table" do
      # Ruby 3.3 reads `it` as a method call, and Ruby 3.4 as a parameter.
      expect(calls.map(&:first) - [:it]).to eq(%i[puts puts create_table])
    end
  end

  context "with a block variable that hides the block variable of a table" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |t|
              [1].each { |t| t.index :name }
              t.index :id
            end
          end
        end
      RUBY
    end

    it "lists only the call on the block variable of the table" do
      expect(calls).to eq([[:"t.index", false], [:create_table, false]])
    end
  end

  context "with tables that hold each other" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |t|
              change_table(:users) { |u| u.index :name }
              t.index :id
            end
          end
        end
      RUBY
    end

    it "gives each call the table of its own block, and says whether the table is created" do
      expect(walker.calls.select { |call| call.name == :"t.index" }.map { |call| [call.table.slice, call.created] })
        .to eq([[":users", false], [":reviews", true]])
    end
  end

  context "with columns that have the option `index:`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            create_table :reviews do |t|
              t.bigint :project_id, index: true
              t.text :body
              t.column :slug, :text, null: false, index: { unique: true }
              t.string :title, null: false
              t.integer :count, index: false
            end
          end
        end
      RUBY
    end

    it "lists the columns with `index:`, also with `index: false`, and no other column" do
      expect(calls).to eq([
        [:"t.bigint", false], [:"t.column", false], [:"t.integer", false], [:create_table, false]
      ])
    end

    it "gives them the table as their first argument" do
      expect(walker.calls.first.arguments.map(&:slice)).to eq([":reviews", ":project_id", "index: true"])
    end
  end
end
