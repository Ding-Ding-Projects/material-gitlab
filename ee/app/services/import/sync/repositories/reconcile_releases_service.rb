# frozen_string_literal: true

module Import
  module Sync
    module Repositories
      # Brings a repository's GitHub releases up to date: it removes the releases deleted on GitHub, then applies every
      # listed one. GitHub can't filter releases by update time, so each pass reads them all. A pass can span several
      # Sidekiq jobs, so progress is checkpointed in a cursor after each page.
      class ReconcileReleasesService < BaseReconcileService
        include ReconcileCursor

        DOMAIN = 'releases'
        CURSOR_NAME = 'release'
        CURSOR_PHASES = %w[releases].freeze
        FAILURE_CODE = 'github_releases_update_failed'
        FAILURE_MESSAGE = 'GitHub release update failed'
        FAILURE_LOG_MESSAGE = 'GitHub release reconciliation failed'
        MAX_PROVIDER_PAGES_PER_INVOCATION = 6

        private

        def reconcile_under_lease(lease_context)
          reset_page_budget!

          target = prepare_target
          return result([], false) unless target

          remove_deleted_releases(lease_context) if target[:page_url].nil?
          target = reconcile_listed_releases(target, lease_context)
          return result([], true) if follow_up_required?

          verify_application_fence!(lease_context)
          apply_success(target)
        end

        # @note A resumed pass keeps its original generation and start time. A newer desired generation that
        #   arrived meanwhile stays pending for a follow-up pass.
        def prepare_target
          repository.with_lock do
            next unless application_current?

            state = locked_state
            next unless state.lagging?

            cursor = resumable_cursor(state) || new_cursor(state)
            state.update!(state: :running, last_sync_started_at: cursor[:started_at], cursor: encode_cursor(cursor))
            cursor
          end
        end

        def new_cursor(state)
          {
            generation: state.desired_generation, started_at: now.call, since: nil, phase: CURSOR_PHASES.first,
            page_url: nil
          }
        end

        def remove_deleted_releases(lease_context)
          WorkItems::RemoveDeletedReleasesService.new(
            repository,
            client: provider_client,
            lease_context: lease_context
          ).execute
        end

        def reconcile_listed_releases(cursor, lease_context)
          release_reconciler = WorkItems::ReconcileReleaseService.new(
            repository,
            client: provider_client,
            verify_fence: -> { lease_context.verify! }
          )

          provider_client.each_page(:releases, cursor[:page_url], repository.provider_full_name, {}) do |page|
            page.objects.each do |provider_release|
              lease_context.renew!
              provider_release = provider_release.to_h
              rejected_object_skipper.execute(kind: :release, provider_object: provider_release) do
                release_reconciler.execute(provider_release)
              end
            end

            load_placeholder_references!
            cursor = checkpoint_page!(cursor, page, phase: CURSOR_PHASES.first, lease_context: lease_context)
            break if follow_up_required?
          end

          cursor
        end

        def rejected_object_skipper
          @rejected_object_skipper ||= WorkItems::RejectedObjectSkipper.new(repository)
        end

        def apply_success(target)
          follow_up = false

          repository.with_lock do
            unless application_current?
              raise Errors::StaleApplicationError, 'GitHub updates changed while releases were being applied'
            end

            state = locked_state
            unless decode_cursor(state.cursor)&.dig(:generation) == target[:generation]
              raise Errors::StaleApplicationError, 'GitHub release progress changed before checkpointing'
            end

            state.synced_generation = [state.synced_generation, target[:generation]].max
            state.state = state.lagging? ? :pending : :current
            state.last_successful_sync_at = target[:started_at]
            state.cursor = nil
            state.last_error_code = nil
            state.last_error_message = nil
            state.save!
            follow_up = state.lagging?
          end

          result([DOMAIN], follow_up)
        end

        def record_failure!(error)
          repository.with_lock do
            state = locked_state
            mark_failed!(state, error) if state.running? || (state.cursor.present? && state.lagging?)
          end
        end

        def locked_state
          repository.sync_states_for_update([DOMAIN]).fetch(DOMAIN)
        end
      end
    end
  end
end
