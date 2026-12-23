# frozen_string_literal: true

module Gitlab
  module Ci
    class Config
      module External
        class Mapper
          # Expands locations to include all files matching the pattern
          class LocationExpander < Base
            private

            def process_without_instrumentation(locations)
              locations.flat_map do |location|
                if location[:project]
                  expand_project_files(location)
                elsif location[:local]
                  expand_wildcard_paths(location)
                else
                  location
                end
              end
            end

            def expand_project_files(location)
              Array.wrap(location[:file]).map do |file|
                location.merge(file: file)
              end
            end

            def expand_wildcard_paths(location)
              # Non-string locations and project-less contexts (e.g. remote, bundled) are handled by File::Local.
              # Bundles never contain wildcard locations; the bundle collector rejects them.
              return location unless location[:local].is_a?(String) && context.project
              return location unless location[:local].include?('*')

              # Remove leading slashes to match repository path format, consistent
              # with how File::Local normalizes paths in its initializer.
              normalized_path = Gitlab::Utils.remove_leading_slashes(location[:local])
              paths = search_files(normalized_path)

              parent_file = context.parent_file

              paths.filter_map do |path|
                # Prevent self-inclusion: skip paths matching the parent file that triggered this wildcard expansion.
                next if parent_file &&
                  parent_file.is_a?(Gitlab::Ci::Config::External::File::Local) &&
                  parent_file.location == path &&
                  parent_file.context.project == context.project

                location.merge(local: path)
              end
            end

            def search_files(path)
              context.project.repository.search_files_by_wildcard_path(path, context.sha)
            rescue GRPC::DeadlineExceeded
              # Same handling as File::Local, so a Gitaly timeout ends the same way for every include type.
              Gitlab::AppJsonLogger.warn(
                Labkit::Fields::CLASS_NAME => self.class.name,
                message: 'CI config Gitaly wildcard search timed out',
                Labkit::Fields::GL_PROJECT_ID => context.project.id,
                Labkit::Fields::ADDITIONAL_DETAILS =>
                  "timeout_s: #{Gitlab::GitalyClient.fast_timeout}, location: #{context.mask_variables_from(path)}"
              )

              raise Context::TimeoutError, Gitlab::Ci::Config::GITALY_TIMEOUT_MESSAGE
            end
          end
        end
      end
    end
  end
end
