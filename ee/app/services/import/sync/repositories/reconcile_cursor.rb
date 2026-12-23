# frozen_string_literal: true

module Import
  module Sync
    module Repositories
      # Cursor checkpointing and placeholder reference saving for the reconcile services whose pass can span several
      # Sidekiq jobs. The including service defines DOMAIN, CURSOR_NAME, CURSOR_PHASES,
      # MAX_PROVIDER_PAGES_PER_INVOCATION and #locked_state, and calls #reset_page_budget! at the start of each job.
      module ReconcileCursor
        PLACEHOLDER_LOAD_FAILURE_MESSAGE = 'GitHub placeholder references could not be saved'

        # @note Runs before the page checkpoint, so a failure leaves the cursor on this page and the retry replays it.
        def self.load_placeholder_references!(project, repository_id:)
          import_state = project.import_state
          return unless import_state&.id
          return unless project.placeholder_reference_store.any?

          response = ::Import::PlaceholderReferences::LoadService.new(
            import_source: ::Import::SOURCE_GITHUB,
            import_uid: import_state.id
          ).execute
          return if response.payload[:error_count] == 0

          raise Errors::PlaceholderReferenceLoadError, PLACEHOLDER_LOAD_FAILURE_MESSAGE
        rescue Errors::PlaceholderReferenceLoadError
          raise
        rescue StandardError => error
          ::Gitlab::ErrorTracking.track_exception(
            error, import_sync_repository_id: repository_id, project_id: project.id
          )
          raise Errors::PlaceholderReferenceLoadError, PLACEHOLDER_LOAD_FAILURE_MESSAGE, cause: nil
        end

        private

        def load_placeholder_references!
          ReconcileCursor.load_placeholder_references!(project, repository_id: repository.id)
        end

        # @note A cursor from a finished generation, or one this code cannot read, is dropped so the
        #   pass restarts from scratch instead of failing on every retry. Replaying is idempotent.
        def resumable_cursor(state)
          return if state.cursor.blank?

          cursor = decode_cursor(state.cursor)
          if cursor.nil?
            log_discarded_cursor
            return
          end

          cursor if cursor[:generation].between?(state.synced_generation + 1, state.desired_generation)
        end

        def log_discarded_cursor
          ::Gitlab::GithubImport::Logger.warn(
            message: "discarding invalid GitHub #{self.class::CURSOR_NAME} cursor",
            import_sync_repository_id: repository.id,
            Labkit::Fields::GL_PROJECT_ID => project.id,
            domain: self.class::DOMAIN
          )
        end

        # rubocop:disable Gitlab/ModuleWithInstanceVariables -- the page budget is per job, not per service instance
        def reset_page_budget!
          @pages_processed = 0
          @follow_up_required = false
        end

        def follow_up_required?
          @follow_up_required
        end

        def require_follow_up_if_out_of_pages!
          @follow_up_required = !pages_left?
        end

        # @note On the last page the saved cursor keeps that page's own URL rather than nil.
        #   A crash before the phase finishes then replays only that page instead of restarting the whole phase.
        def checkpoint_page!(cursor, page, phase:, lease_context:, last_page: false)
          next_url = page.next_url unless last_page
          cursor = persist_cursor!(
            cursor.merge(phase: phase, page_url: next_url || page.url), lease_context: lease_context
          )
          @pages_processed += 1
          @follow_up_required = next_url.present? && !pages_left?

          cursor
        end

        def pages_left?
          @pages_processed < self.class::MAX_PROVIDER_PAGES_PER_INVOCATION
        end
        # rubocop:enable Gitlab/ModuleWithInstanceVariables

        def persist_cursor!(cursor, lease_context:)
          lease_context.verify!

          repository.with_lock do
            unless application_current?
              raise Errors::StaleApplicationError,
                "GitHub updates changed while #{self.class::CURSOR_NAME} progress was being saved"
            end

            state = locked_state
            unless state.lagging? && decode_cursor(state.cursor)&.dig(:generation) == cursor[:generation]
              raise Errors::StaleApplicationError,
                "GitHub #{self.class::CURSOR_NAME} progress changed during reconciliation"
            end

            state.update!(cursor: encode_cursor(cursor))
          end

          cursor
        end

        def decode_cursor(raw_cursor)
          payload = ::Gitlab::Json::SafeParser.parse(raw_cursor.to_s)
          generation, phase, page_url = payload.values_at('generation', 'phase', 'page_url')
          valid = generation.is_a?(Integer) && cursor_phase_valid?(phase) &&
            (page_url.nil? || page_url.is_a?(String))
          raise ArgumentError, 'invalid cursor' unless valid

          {
            generation: generation,
            started_at: Time.iso8601(payload['started_at']).in_time_zone,
            since: payload['since'] && Time.iso8601(payload['since']).in_time_zone,
            phase: phase,
            page_url: page_url
          }
        rescue JSON::ParserError, ArgumentError, TypeError, NoMethodError
          nil
        end

        def cursor_phase_valid?(phase)
          self.class::CURSOR_PHASES.include?(phase)
        end

        def encode_cursor(cursor)
          ::Gitlab::Json.generate(
            generation: cursor[:generation],
            started_at: cursor[:started_at].iso8601(6),
            since: cursor[:since]&.iso8601(6),
            phase: cursor[:phase],
            page_url: cursor[:page_url]
          )
        end
      end
    end
  end
end
