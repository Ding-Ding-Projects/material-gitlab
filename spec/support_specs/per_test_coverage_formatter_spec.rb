# frozen_string_literal: true

require 'fast_spec_helper'
require 'coverage'
require 'stringio'

require_relative '../support/per_test_coverage_formatter'

RSpec.describe Support::PerTestCoverageFormatter, feature_category: :tooling do # rubocop:disable RSpec/SpecFilePathFormat -- support_specs is the conventional location for specs testing spec/support files
  let(:project_dir) { '/builds/gitlab-org/gitlab' }
  let(:output) { StringIO.new }
  let(:formatter) { described_class.new(output) }
  let(:ndjson_file) { StringIO.new }

  let(:example_stub) { Struct.new(:id, keyword_init: true) }
  let(:example_notification_stub) { Struct.new(:example, keyword_init: true) }

  def notification_for(id)
    example_notification_stub.new(example: example_stub.new(id: id))
  end

  before do
    stub_const("#{described_class}::PROJECT_DIR_PREFIX_RE", %r{\A#{Regexp.escape(project_dir)}/})
    stub_env('CI_JOB_NAME_SLUG', 'rspec-unit-pg17-1-24')
    allow(FileUtils).to receive(:mkdir_p)
    allow(File).to receive(:open).and_return(ndjson_file)
    # Keep the recorder off real models so later specs in the job are untouched.
    allow(ActiveRecord::Base).to receive(:prepend)
    allow(ActiveModel::API).to receive(:prepend)
    # Records built by spec_helper hooks would add their concern files.
    described_class.used_classes.each_value(&:clear)
  end

  after do
    described_class.used_classes.each_value(&:clear)
  end

  describe 'registered notifications' do
    it 'does not listen to example_started, so let_it_be and before_all coverage reaches the record' do
      expect(RSpec::Core::Formatters::Loader.formatters[described_class])
        .not_to include(:example_started)
    end
  end

  describe '#example_group_started' do
    def group_notification(top_level:)
      double(group: double(top_level?: top_level))
    end

    it 'discards coverage from loading spec files before a top-level group' do
      expect(Coverage).to receive(:result).with(stop: false, clear: true)

      formatter.example_group_started(group_notification(top_level: true))
    end

    it 'keeps coverage for a nested group so the parent setup is not lost' do
      expect(Coverage).not_to receive(:result)

      formatter.example_group_started(group_notification(top_level: false))
    end
  end

  describe '#example_finished' do
    it 'writes one NDJSON line with the example id and per-file line hits' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/models/user.rb" => { lines: [1, nil, 2, 0], branches: {} }
      )

      formatter.example_finished(notification_for('./spec/models/user_spec.rb[1:1]'))

      expect(ndjson_file.string).to eq(
        "#{Gitlab::Json.generate(id: './spec/models/user_spec.rb[1:1]',
          files: { 'app/models/user.rb' => [1, nil, 2, 0] })}\n"
      )
    end

    it 'reads coverage once per example, which includes setup run since the last clear (let_it_be, before_all)' do
      expect(Coverage).to receive(:result).with(stop: false, clear: true).once.and_return(
        "#{project_dir}/spec/factories/ci/builds.rb" => [1, nil], "#{project_dir}/app/foo.rb" => [1, 2]
      )

      formatter.example_finished(notification_for('id1'))

      record = Gitlab::Json.safe_parse(ndjson_file.string)
      expect(record['files']).to eq('spec/factories/ci/builds.rb' => [1, nil], 'app/foo.rb' => [1, 2])
    end

    it 'writes one line per example when called multiple times' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))
      formatter.example_finished(notification_for('id2'))

      lines = ndjson_file.string.each_line.to_a
      expect(lines.length).to eq(2)
      expect(Gitlab::Json.safe_parse(lines[0])['id']).to eq('id1')
      expect(Gitlab::Json.safe_parse(lines[1])['id']).to eq('id2')
    end

    it 'filters out files outside CI_PROJECT_DIR' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} },
        '/usr/lib/ruby/3.3.0/json.rb' => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      record = Gitlab::Json.safe_parse(ndjson_file.string)
      expect(record['files'].keys).to contain_exactly('app/foo.rb')
    end

    it 'filters out files with no positive line hits' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/touched.rb" => { lines: [1], branches: {} },
        "#{project_dir}/app/untouched.rb" => { lines: [nil, 0, nil], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      record = Gitlab::Json.safe_parse(ndjson_file.string)
      expect(record['files'].keys).to contain_exactly('app/touched.rb')
    end

    it 'is a no-op when the delta has no qualifying files' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        '/usr/lib/ruby/3.3.0/json.rb' => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      expect(File).not_to have_received(:open)
      expect(ndjson_file.string).to be_empty
    end

    it 'accepts a bare line array (plain line mode)' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => [1, nil, 2]
      )

      formatter.example_finished(notification_for('id1'))

      record = Gitlab::Json.safe_parse(ndjson_file.string)
      expect(record['files']).to eq('app/foo.rb' => [1, nil, 2])
    end

    it 'skips files whose value is neither a hash with :lines nor an array' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      expect(ndjson_file.string).to be_empty
    end

    it 'opens the output file once across multiple examples' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))
      formatter.example_finished(notification_for('id2'))

      expect(File).to have_received(:open).once
    end
  end

  describe 'model classes used by an example' do
    # spec_helper hooks call the real ApplicationRecord, so stub it only when absent.
    let(:application_record) do
      defined?(::ApplicationRecord) ? ::ApplicationRecord : stub_const('ApplicationRecord', Class.new)
    end

    let(:concern) { stub_const('SavedReplyConcern', Module.new) }
    let(:helper) { stub_const('SomeHelper', Module.new) }
    let(:model) do
      concern_module = concern
      helper_module = helper
      stub_const('SavedReply', Class.new(application_record) do
        include concern_module
        include helper_module
      end)
    end

    before do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return({})
      allow(Object).to receive(:const_source_location).and_call_original
      allow(Object).to receive(:const_source_location).with('SavedReplyConcern')
        .and_return(["#{project_dir}/app/models/concerns/saved_reply_concern.rb", 3])
      allow(Object).to receive(:const_source_location).with('SomeHelper')
        .and_return(["#{project_dir}/lib/some_helper.rb", 1])
      allow(Object).to receive(:const_source_location).with('SavedReply')
        .and_return(["#{project_dir}/app/models/users/saved_reply.rb", 3])
    end

    def written_files
      Gitlab::Json.safe_parse(ndjson_file.string)['files']
    end

    it 'links the concern files of a model built in the example' do
      described_class.used_classes[:built] << model

      formatter.example_finished(notification_for('id1'))

      expect(written_files).to eq('app/models/concerns/saved_reply_concern.rb' => [1])
    end

    it 'keeps the line coverage the example recorded for a linked file' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/models/concerns/saved_reply_concern.rb" => [nil, 0, 2]
      )
      described_class.used_classes[:built] << model

      formatter.example_finished(notification_for('id1'))

      expect(written_files).to eq('app/models/concerns/saved_reply_concern.rb' => [nil, 0, 2])
    end

    it 'links the model file of a validated model that has a JSON schema' do
      json_schema_validator = stub_const('JsonSchemaValidator', Class.new)
      validators = [json_schema_validator.new]
      model.define_singleton_method(:validators) { validators }
      described_class.used_classes[:validated] << model

      formatter.example_finished(notification_for('id1'))

      expect(written_files).to eq('app/models/users/saved_reply.rb' => [1])
    end

    it 'skips a validated model without a JSON schema' do
      stub_const('JsonSchemaValidator', Class.new)
      model.define_singleton_method(:validators) { [] }
      described_class.used_classes[:validated] << model

      formatter.example_finished(notification_for('id1'))

      expect(ndjson_file.string).to be_empty
    end

    it 'forgets classes recorded while loading spec files' do
      described_class.used_classes[:built] << model

      formatter.example_group_started(double(group: double(top_level?: true)))
      formatter.example_finished(notification_for('id1'))

      expect(ndjson_file.string).to be_empty
    end

    it 'does not link a model built in the previous example' do
      described_class.used_classes[:built] << model
      formatter.example_finished(notification_for('id1'))

      formatter.example_finished(notification_for('id2'))

      expect(ndjson_file.string.lines.map { |line| Gitlab::Json.safe_parse(line)['id'] }).to eq(['id1'])
    end

    it 'links concerns in a namespaced concerns folder' do
      allow(Object).to receive(:const_source_location).with('SavedReplyConcern')
        .and_return(["#{project_dir}/app/models/clusters/concerns/provider_status.rb", 3])
      described_class.used_classes[:built] << model

      formatter.example_finished(notification_for('id1'))

      expect(written_files).to eq('app/models/clusters/concerns/provider_status.rb' => [1])
    end

    it 'links the EE module of a model' do
      ee_module = stub_const('EE::SavedReply', Module.new)
      # prepend is stubbed above; include adds the module to ancestors the same way.
      model.include(ee_module)
      allow(Object).to receive(:const_source_location).with('EE::SavedReply')
        .and_return(["#{project_dir}/ee/app/models/ee/saved_reply.rb", 3])
      described_class.used_classes[:built] << model

      formatter.example_finished(notification_for('id1'))

      expect(written_files.keys)
        .to contain_exactly('app/models/concerns/saved_reply_concern.rb', 'ee/app/models/ee/saved_reply.rb')
    end

    it 'skips modules of an anonymous model whose names are not constant paths' do
      concern_module = concern
      anonymous_model = Class.new(application_record) { include concern_module }
      generated_methods = Module.new
      anonymous_model.const_set(:AnonymousGeneratedMethods, generated_methods)
      anonymous_model.include(generated_methods)
      described_class.used_classes[:built] << anonymous_model

      formatter.example_finished(notification_for('id1'))

      expect(written_files).to eq('app/models/concerns/saved_reply_concern.rb' => [1])
    end
  end

  describe 'RecordRecorder' do
    it 'records the class of each record built, loaded or validated' do
      record_class = Class.new do
        prepend Support::PerTestCoverageFormatter::RecordRecorder

        def initialize(*); end

        def init_with_attributes(*); end

        def valid?(*)
          true
        end
      end

      record = record_class.new
      record.init_with_attributes(nil)
      record.valid?

      expect(described_class.used_classes)
        .to eq(built: Set[record_class], validated: Set[record_class])
    end
  end

  describe 'output file path' do
    it 'lands under tmp/ with rspec prefix, the job slug, and a random hex' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      expect(File).to have_received(:open).with(
        match(%r{\Atmp/per-test-coverage-rspec-rspec-unit-pg17-1-24-[0-9a-f]{12}\.ndjson\z}),
        'w'
      )
    end

    it 'falls back to "local" when CI_JOB_NAME_SLUG is unset' do
      stub_env('CI_JOB_NAME_SLUG', nil)
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      expect(File).to have_received(:open).with(
        match(%r{\Atmp/per-test-coverage-rspec-local-[0-9a-f]{12}\.ndjson\z}),
        'w'
      )
    end

    it 'creates the parent directory before opening the file' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )

      formatter.example_finished(notification_for('id1'))

      expect(FileUtils).to have_received(:mkdir_p).with('tmp')
    end
  end

  describe '#stop' do
    it 'closes the output file when one was opened' do
      allow(Coverage).to receive(:result).with(stop: false, clear: true).and_return(
        "#{project_dir}/app/foo.rb" => { lines: [1], branches: {} }
      )
      formatter.example_finished(notification_for('id1'))

      expect { formatter.stop(double) }.to change { ndjson_file.closed? }.from(false).to(true)
    end

    it 'is a no-op when no file was opened' do
      expect { formatter.stop(double) }.not_to raise_error
      expect(File).not_to have_received(:open)
    end
  end
end
