# frozen_string_literal: true

# RSpec formatter that writes per-test, per-source-file, per-line coverage
# data in the format consumed by the `gitlab_quality-test_tooling` gem's
# `--per-test-coverage` flag.
#
# Activation lives in spec/support/rspec.rb and requires both `ENV['CI']`
# and `ENV['GLCI_PER_TEST_COVERAGE'] == 'true'`. With either unset, the
# formatter does not attach.
#
# Capture strategy: SimpleCov starts `Coverage` (lines only) in `spec_helper`,
# so the `before(:suite)` start in spec/support/rspec.rb is skipped. Call
# `Coverage.result(stop: false, clear: true)` after each example to read
# (and reset) the delta for that example. Each example's data is streamed
# to disk as a single NDJSON line, which bounds memory to one example's
# worth of data regardless of suite size.

require 'coverage'
require 'fileutils'
require 'rspec/core/formatters/base_formatter'
require 'securerandom'

module Support
  class PerTestCoverageFormatter < RSpec::Core::Formatters::BaseFormatter
    RSpec::Core::Formatters.register self, :example_group_started, :example_finished, :stop

    CONCERN_PATH_RE = %r{/app/models/(?:ee/|(?:.+/)?concerns/)}
    PROJECT_DIR_PREFIX_RE = %r{\A#{Regexp.escape(ENV.fetch('CI_PROJECT_DIR', '/builds/gitlab-org/gitlab'))}/}

    # Concern declarations run once at load, so line coverage misses them.
    module RecordRecorder
      def initialize(...)
        PerTestCoverageFormatter.used_classes[:built] << self.class
        super
      end

      def init_with_attributes(...)
        PerTestCoverageFormatter.used_classes[:built] << self.class
        super
      end

      def valid?(...)
        PerTestCoverageFormatter.used_classes[:validated] << self.class
        super
      end
    end

    def self.used_classes
      @used_classes ||= { built: Set.new, validated: Set.new }
    end

    def initialize(output)
      super
      @file = nil
      @class_files = {}
      ActiveRecord::Base.prepend(RecordRecorder)
      ActiveModel::API.prepend(RecordRecorder)
    end

    # Discard coverage from loading spec files. Nested groups keep their parent's setup.
    def example_group_started(notification)
      return unless notification.group.top_level?

      Coverage.result(stop: false, clear: true)
      self.class.used_classes.each_value(&:clear)
    end

    def example_finished(notification)
      per_file = extract_per_file(Coverage.result(stop: false, clear: true))
      # Selection reads only the file link, so one line is enough.
      class_files.each { |path| per_file[path] ||= [1] }
      self.class.used_classes.each_value(&:clear)
      return if per_file.empty?

      ensure_file_open
      @file.puts(Gitlab::Json.generate(id: notification.example.id, files: per_file))
    end

    def stop(_notification)
      @file&.close
      @file = nil
    end

    private

    def class_files
      used = self.class.used_classes
      files = used[:built].flat_map { |klass| @class_files[[:concerns, klass]] ||= concern_files(klass) }
      files += used[:validated].flat_map { |klass| @class_files[[:schema_model, klass]] ||= schema_model_files(klass) }
      files.uniq
    end

    def concern_files(klass)
      modules = (klass.ancestors - ApplicationRecord.ancestors) |
        (klass.singleton_class.ancestors - ApplicationRecord.singleton_class.ancestors)
      project_paths(modules.filter_map { |mod| source_file(mod.name) }.grep(CONCERN_PATH_RE))
    end

    # The selector finds a changed schema's specs through the model naming it.
    def schema_model_files(klass)
      return [] unless klass.respond_to?(:validators) && klass.validators.any?(JsonSchemaValidator)

      project_paths([source_file(klass.name)].compact)
    end

    # Anonymous classes have names like "#<Class:0x...>::Foo" that raise here.
    def source_file(name)
      Object.const_source_location(name)&.first if name
    rescue NameError
      nil
    end

    def project_paths(paths)
      paths.uniq.filter_map { |path| path.sub(PROJECT_DIR_PREFIX_RE, '') if PROJECT_DIR_PREFIX_RE.match?(path) }
    end

    def ensure_file_open
      return if @file

      path = "tmp/per-test-coverage-rspec-#{ENV.fetch('CI_JOB_NAME_SLUG', 'local')}-#{SecureRandom.hex(6)}.ndjson"
      FileUtils.mkdir_p(File.dirname(path))
      @file = File.open(path, 'w')
    end

    # `Coverage.result` returns `{lines: [...], branches: {...}}` per file in
    # default mode and a bare array in plain line mode. Filter to repo files
    # with at least one positive line hit, strip the project-dir prefix,
    # keep only the line-hit array.
    def extract_per_file(raw)
      @zero_lines ||= {}
      raw.each_with_object({}) do |(path, data), out|
        next unless PROJECT_DIR_PREFIX_RE.match?(path)

        lines = data.is_a?(Hash) ? data[:lines] : data
        next unless lines.is_a?(Array)
        next if lines == (@zero_lines[path] ||= lines.map { |v| v && 0 })

        out[path.sub(PROJECT_DIR_PREFIX_RE, '')] = lines
      end
    end
  end
end
