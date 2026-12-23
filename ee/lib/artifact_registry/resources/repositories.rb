# frozen_string_literal: true

module ArtifactRegistry
  module Resources
    class Repositories < Base
      def repository(slug:, name:, include_permissions: false)
        guard_segments!(slug: slug, name: name)

        nil_on_missing do
          response = user_request(:get, repository_path(slug, name), slug: slug,
            query: permissions_query(include_permissions))
          attributes = success_body(response, expected: Hash, slug: slug)

          repository_with_verdicts(attributes, read: :repository, slug: slug, requested: include_permissions)
        end
      end

      def repositories(
        slug:, format: nil, kind: nil, sort: nil, order: nil, limit: nil, cursor: nil, include_permissions: false)
        guard_segments!(slug: slug)

        query = { format: format, kind: kind, sort: sort, order: order, limit: limit, cursor: cursor }.compact
          .merge(permissions_query(include_permissions))

        # Logged because an unreachable namespace can equally mean the slug this caller holds has
        # drifted from Artifact Registry's.
        nil_on_missing(log: true, slug: slug) do
          response = user_request(:get, repositories_path(slug), slug: slug, query: query)
          attributes_list, permissions = repository_list(response, slug: slug)

          cursors = link_cursors(response, slug: slug)

          Page.new(
            nodes: attributes_list.map do |attributes|
              repository_with_verdicts(attributes, read: :repositories, slug: slug, requested: include_permissions)
            end,
            next_cursor: cursors[:next],
            prev_cursor: cursors[:prev],
            permissions: verdicts(permissions, scope: :namespace, read: :repositories, slug: slug,
              requested: include_permissions)
          )
        end
      end

      # @note No 501 rescue, unlike {ArtifactRegistry::Client#version_statistics}: this route shipped with its handler.
      def repository_statistics(slug:, repository_name:, format:)
        guard_format!(format, Formats::ARTIFACT_FORMATS)
        guard_segments!(slug: slug, repository_name: repository_name)

        path = repository_statistics_path(slug, repository_name)
        count_key = "#{Formats.collection(format)}_count"

        nil_on_missing do
          response = user_request(:get, path, slug: slug)
          attributes = success_body(response, expected: Hash, slug: slug)

          raise_unexpected_success(response, slug: slug) if missing_expected_keys?(attributes, count_key)

          RepositoryStatistics.new(attributes)
        end
      end

      # @note AR takes one settings object; three keywords let each shape be checked against the format and kind.
      # rubocop:disable Metrics/ParameterLists -- mirrors the AR create contract
      def create_repository(
        slug:, name:, format:, kind: nil, visibility: nil, description: nil, settings: nil,
        rpm_settings: nil, debian_settings: nil, upstream_repository_ids: nil
      )
        guard_segments!(slug: slug, name: name)
        guard_present!(format: format)
        guard_create_settings!(format: format, kind: kind, settings: settings, rpm_settings: rpm_settings,
          debian_settings: debian_settings)

        if upstream_repository_ids && kind != Repository::KIND_VIRTUAL
          raise ArgumentError, 'upstream_repository_ids is only accepted for a virtual repository'
        end

        body = { name: name, format: format, kind: kind, visibility: visibility, description: description,
                 settings: settings || rpm_settings || debian_settings,
                 upstream_repository_ids: upstream_repository_ids }.compact
        response = user_request(:post, repositories_path(slug), slug: slug, body: body)

        Repository.new(success_body(response, expected: Hash, slug: slug))
      end
      # rubocop:enable Metrics/ParameterLists

      # @note No format check: the repository's format is not known here, so the caller checks it.
      def update_repository(
        slug:, name:, visibility: NOT_PROVIDED, description: NOT_PROVIDED, settings: NOT_PROVIDED,
        rpm_settings: NOT_PROVIDED, debian_settings: NOT_PROVIDED, upstream_repository_ids: NOT_PROVIDED
      )
        guard_segments!(slug: slug, name: name)
        raise ArgumentError, 'settings must not be nil' if settings.nil?
        raise ArgumentError, 'rpm_settings must not be nil' if rpm_settings.nil?
        raise ArgumentError, 'debian_settings must not be nil' if debian_settings.nil?
        raise ArgumentError, 'upstream_repository_ids must not be nil' if upstream_repository_ids.nil?

        provided_settings = provided_fields(settings: settings, rpm_settings: rpm_settings,
          debian_settings: debian_settings)

        if provided_settings.size > 1
          raise ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive'
        end

        body = provided_fields(visibility: visibility, description: description,
          settings: provided_settings.values.fetch(0, NOT_PROVIDED), upstream_repository_ids: upstream_repository_ids)
        raise ArgumentError, 'at least one mutable field is required' if body.empty?

        response = user_request(:patch, repository_path(slug, name), slug: slug, body: body)

        Repository.new(success_body(response, expected: Hash, slug: slug))
      end

      def delete_repository(slug:, name:)
        guard_segments!(slug: slug, name: name)

        response = user_request(:delete, repository_path(slug, name), slug: slug, query: { destructive: true })

        raise_unexpected_success(response, slug: slug) unless [202, 204].include?(response.status)

        true
      rescue ApiError => e
        # False, not an error: the delete is idempotent, but callers that audit need to know nothing changed.
        return false if e.status == 404 && e.code == 'not_found'

        log_error(e, method: :delete, code: e.code, slug: slug) if e.status == 400

        raise
      end

      private

      def guard_create_settings!(format:, kind:, settings:, rpm_settings:, debian_settings:)
        remote = kind == Repository::KIND_REMOTE
        raise ArgumentError, 'settings is only accepted for a remote repository' if settings && !remote

        # nil kind resolves to hosted at AR.
        hosted = [nil, Repository::KIND_HOSTED].include?(kind)
        if rpm_settings && !(format == 'rpm' && hosted)
          raise ArgumentError, 'rpm_settings is only accepted for a hosted rpm repository'
        end

        if debian_settings && !(format == 'debian' && hosted)
          raise ArgumentError, 'debian_settings is only accepted for a hosted debian repository'
        end

        raise ArgumentError, 'settings is required for a remote repository' if remote && settings.nil?
      end

      def repository_list(response, slug:)
        [enveloped_list(response, 'repositories', slug: slug), response.body['permissions']]
      end

      def repository_with_verdicts(attributes, read:, slug:, requested:)
        Repository.new(attributes,
          verdicts(attributes['permissions'], scope: :repository, read: read, slug: slug, requested: requested))
      end
    end
  end
end
