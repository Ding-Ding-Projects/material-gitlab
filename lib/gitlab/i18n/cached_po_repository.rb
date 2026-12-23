# frozen_string_literal: true

require 'fast_gettext'
require 'fast_gettext/po_file'
require 'fast_gettext/translation_repository/po'
require_relative 'translation_cache'

module Gitlab
  module I18n
    # A `:po` translation repository that restores each locale from a build-time
    # msgpack dump (see TranslationCache) when `cache_enabled:` is true, and otherwise parses the `.po` file.
    # It needs a `cache_root:` option, the application root that holds `public/assets/translations`.
    # Each lazy locale load is logged and counted, whether or not the cache is enabled.
    #
    # This file is loaded before the autoloader, so it must not depend on Rails or autoloaded constants.
    class CachedPoRepository < FastGettext::TranslationRepository::Po
      class CachedPoFile < FastGettext::PoFile
        protected

        # @note This and CachedPoRepository#find_and_store_files override protected fast_gettext methods.
        #   If a fast_gettext upgrade renames either one, the cache stops being used without an error.
        def load_data
          started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          state, reason = restore_state

          if state
            @data = state
          else
            super
          end

          record_load(state ? 'cache' : 'po', reason, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at)
        end

        private

        def restore_state
          # Dumps are built with ignore_fuzzy: true, so they don't apply to other options.
          return [nil, 'disabled'] unless @options[:cache_enabled] && @options[:ignore_fuzzy] == true
          return [nil, 'disabled'] unless @filename.is_a?(String)

          TranslationCache.fetch(@filename, root: @options[:cache_root])
        end

        def record_load(source, reason, duration_s)
          locale = File.basename(File.dirname(@filename.to_s))

          if defined?(::Gitlab::Metrics)
            ::Gitlab::Metrics
              .counter(:gitlab_i18n_translation_loads_total, 'Lazy translation locale loads')
              .increment(source: source, cache_result: reason, locale: locale)
          end

          return unless defined?(::Gitlab::AppJsonLogger)

          ::Gitlab::AppJsonLogger.info(
            Labkit::Fields::LOG_MESSAGE => 'Translation locale loaded',
            Labkit::Fields::CLASS_NAME => self.class.name,
            Labkit::Fields::DURATION_S => duration_s.round(6),
            source: source,
            cache_result: reason,
            locale: locale,
            repository: @filename.to_s.include?('/jh/locale/') ? 'jh/locale' : 'locale'
          )
        rescue StandardError
          # Instrumentation must never break translation.
          nil
        end
      end

      # @note The state is a plain Hash copy, so dumps don't depend on parser classes.
      def self.parse_state(po_path)
        FastGettext::PoFile.new(po_path, ignore_fuzzy: true).data.to_h
      end

      protected

      def find_and_store_files(name, options)
        raise ArgumentError, 'cache_root is required' unless options[:cache_root]

        find_files_in_locale_folders("#{name}.po", options[:path]) do |_locale, file|
          CachedPoFile.new(file, options)
        end
      end
    end
  end
end
