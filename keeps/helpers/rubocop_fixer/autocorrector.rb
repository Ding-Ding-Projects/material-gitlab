# frozen_string_literal: true

require 'open3'
require 'pathname'
require_relative 'file_helper'

module Keeps
  module Helpers
    module RubocopFixer
      class Autocorrector
        Fixes = Data.define(:fixed, :partly_fixed) do
          def files
            fixed + partly_fixed
          end
        end

        def initialize(logger:, limit:, max_batches:, skip_file:)
          @file_helper = FileHelper.new
          @logger = logger
          @limit = limit
          @max_batches = max_batches
          @skip_file = skip_file
        end

        # @note Batches before the first fix don't count toward `max_batches`, so the walk always reaches a fixable
        #   file. Returns nil when RuboCop fails before anything is fixed.
        def fix(rule, todo_file, files)
          fixed = []
          partly_fixed = []
          remaining = files
          batches_since_first_fix = 0
          failed = false

          while remaining.any? && fixed.count + partly_fixed.count < limit && batches_since_first_fix < max_batches
            batch = remaining.first(limit - fixed.count - partly_fixed.count)
            remaining = remaining.drop(batch.count)

            batch_fixes = fix_batch(rule, todo_file, batch)
            failed = batch_fixes.nil?
            break if failed

            fixed.concat(batch_fixes.fixed)
            partly_fixed.concat(batch_fixes.partly_fixed)
            batches_since_first_fix += 1 if fixed.any? || partly_fixed.any?
          end

          fixes = Fixes.new(fixed: fixed, partly_fixed: partly_fixed)
          return fixes if fixes.files.any?
          return if failed

          file_helper.skip_cop(skip_file, rule)
          fixes
        end

        def autocorrect(files)
          rubocop('--autocorrect', '--force-exclusion', *files)
        end

        # @note Checks every cop, not only the one being fixed, because autocorrect runs every cop and can add
        #   offenses for others. Their todo exclusions still apply, so only new offenses count.
        def offending_files(files)
          out = rubocop('--format', 'files', '--force-exclusion', *files)
          out.lines.map { |path| Pathname(path.strip).relative_path_from(Pathname.pwd).to_s }
        end

        def changed_files(files)
          ::Gitlab::Housekeeper::Shell.execute('git', 'diff', '--name-only', '--', *files).lines(chomp: true)
        end

        private

        attr_reader :file_helper, :logger, :limit, :max_batches, :skip_file

        # @note RuboCop exits with 1 when offenses remain. Anything else, including being killed, is a failure.
        def rubocop(*args)
          out, err, status = Open3.capture3(ENV.to_h.merge('REVEAL_RUBOCOP_TODO' => nil), 'rubocop', *args)
          return out if status.success? || status.exitstatus == 1

          raise ::Gitlab::Housekeeper::Shell::Error, "Failed with #{status}\nOutput: #{out}\nError: #{err}\n"
        end

        # @note RuboCop skips excluded files, so their exclusions come off before autocorrecting. Earlier batches
        #   changed the todo file, so it is restored from its content rather than from git.
        def fix_batch(rule, todo_file, files)
          todo = File.read(todo_file)
          file_helper.remove_exclusions(todo_file, files)
          autocorrect(files)
          still_offending = offending_files(files)
          fixed = files - still_offending
          # `partly_fixed` needs the exclusions back to tell new offenses from other cops apart.
          File.write(todo_file, todo)
          partly_fixed = partly_fixed(still_offending)
          unfixed = still_offending - partly_fixed

          if still_offending.any?
            logger.warn "#{still_offending.count} files still have offenses after autocorrecting #{rule}, " \
              "#{partly_fixed.count} of them partly fixed. Keeping them excluded"
          end

          ::Gitlab::Housekeeper::Shell.execute('git', 'checkout', '--', *unfixed) if unfixed.any?
          FileUtils.rm(todo_file) if fixed.any? && file_helper.remove_exclusions(todo_file, fixed) == 0

          Fixes.new(fixed: fixed, partly_fixed: partly_fixed)
        rescue ::Gitlab::Housekeeper::Shell::Error => e
          logger.warn "RuboCop failed for #{rule}, reverting: #{e.message}"
          File.write(todo_file, todo)
          ::Gitlab::Housekeeper::Shell.execute('git', 'checkout', '--', *files)
          nil
        end

        # @note With their exclusions back, files autocorrect changed keep only the offenses of the cop being fixed,
        #   unless autocorrect added offenses for other cops.
        def partly_fixed(still_offending)
          return [] if still_offending.empty?

          changed = changed_files(still_offending)
          return [] if changed.empty?

          changed - offending_files(changed)
        end
      end
    end
  end
end
