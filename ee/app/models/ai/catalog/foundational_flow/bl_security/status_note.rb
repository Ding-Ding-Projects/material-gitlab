# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module BlSecurity
        # Keeps one status note per merge request for a business logic security scan, so the merge
        # request says whether a scan is queued, finished, failed or stopped, and links the Duo
        # session and the workload job. The note is rendered from the session's current status every
        # time, so a retried job or a session hook that arrives out of order leaves one correct note.
        module StatusNote
          extend Gitlab::ExclusiveLeaseHelpers

          MARKER_PREFIX = '<!-- bl_security_scan_status:'
          MARKER_SUFFIX = ' -->'
          NOTE_WORKFLOW_ID = /#{MARKER_PREFIX}(\d+)#{MARKER_SUFFIX}/
          NoteNotSavedError = Class.new(StandardError)

          # Planted markers past this many only cost a new note, never a frozen one.
          CANDIDATE_NOTES = 10

          module_function

          # The hooks the flow declares, as lambdas so the resolver validator accepts them. The run
          # hook's caller already rescues.
          ON_RUN_FINISHED = ->(project:, resource:, response:, workflow:) { StatusNote.sync(workflow) } # rubocop:disable Lint/UnusedBlockArgument -- the resolver contract
          ON_SESSION_ENDED = ->(workflow:) { StatusNote.sync_after_session(workflow) }

          # @note A note the session hook cannot write is logged against the workflow and retried by
          #   SessionLifecycleWorker, which is safe: the note renders the current status and the
          #   workflow id stops an older session overwriting a newer one.
          def sync_after_session(workflow)
            sync(workflow)
          rescue StandardError => e
            ::Gitlab::ErrorTracking.track_and_raise_exception(e, workflow_id: workflow.id,
              project_id: workflow.project_id)
          end

          def sync(workflow)
            return if workflow.nil?
            return unless ::Feature.enabled?(:bl_security_status_note, workflow.project.root_ancestor)

            merge_request = Definition.merge_request_for(workflow)
            return unless merge_request

            # A stop from the UI, a stuck-session cleanup or a concurrency-limited job ends the
            # session with no linked identity, so the composite check would refuse the account.
            ::Gitlab::Auth::Identity.link_temporarily(workflow.service_account, workflow.user) do
              next unless can_note?(workflow.service_account, merge_request)

              # Building the text reads the workload and its job, so it stays out of the lock.
              note_text = text(workflow)

              in_lock("bl_security_status_note:#{merge_request.id}",
                ttl: 10.seconds, retries: 10, sleep_sec: 0.1.seconds) do
                write_note(merge_request, workflow, note_text)
              end
            end
          rescue ::Gitlab::Auth::Identity::IdentityLinkMismatchError => e
            # The request links the account to another user. Retrying will not change that.
            ::Gitlab::ErrorTracking.track_exception(e, workflow_id: workflow.id,
              project_id: workflow.project_id)
            nil
          end

          # @note CreateService drops internal: true when its own identity check fails, so this
          #   asks the same question the same way, with the composite identity check on.
          def can_note?(service_account, merge_request)
            Ability.allowed?(service_account, :create_note, merge_request) &&
              Ability.allowed?(service_account, :mark_note_as_internal, merge_request)
          end

          # @note A newer session replaces the note; an older session's late hook leaves it alone.
          def write_note(merge_request, workflow, note_text)
            note = find_note(merge_request, workflow.service_account, workflow)
            return if note && note_workflow_id(note) > workflow.id
            return if note && note.note == note_text
            # update! so a failed write reaches sync_after_session and the worker retries it.
            return note.update!(note: note_text) if note
            # A merge request that closed or merged mid-scan keeps the note it has, but gets no new one.
            return unless merge_request.opened?

            # A trigger fired by another flow's call inherits its session id, which would link the note to it.
            ::Gitlab::ApplicationContext.with_context(duo_workflow_id: nil) do
              # rubocop:disable CodeReuse/ServiceClass -- posting needs the service-account author
              note = ::Notes::CreateService.new(
                merge_request.project, workflow.service_account,
                noteable: merge_request, note: note_text, internal: true
              ).execute
              # rubocop:enable CodeReuse/ServiceClass
              # The service returns an unsaved note instead of raising, so the worker never retries.
              next if note.persisted?

              raise NoteNotSavedError,
                "workflow #{workflow.id}, merge request #{merge_request.id}: " \
                  "#{note.errors.full_messages.to_sentence}"
            end
          end

          # @note The flow's agent has the account's token, so it can post an internal note with any
          #   marker. A marker counts only when it names a scan session on this merge request, which
          #   the agent cannot make up. `user` lets the three-column index on (noteable_id,
          #   noteable_type, system) answer this in one scan.
          def find_note(merge_request, service_account, workflow = nil)
            notes = merge_request.notes.user.where(internal: true).authored_by(service_account)
              .note_starting_with(MARKER_PREFIX).order(id: :desc).limit(CANDIDATE_NOTES).to_a
            return if notes.empty?

            session_ids = scan_session_ids(merge_request, notes.map { |note| note_workflow_id(note) })
            session_ids << workflow.id if workflow
            # The newest session wins, and its first note: a copy planted later never takes it over.
            notes.select { |note| session_ids.include?(note_workflow_id(note)) }
              .min_by { |note| [-note_workflow_id(note), note.id] }
          end

          # @note One query, inside the lock: a triggered scan's goal is its merge request's IID, and
          #   a session started by hand on the merge request's head pipeline carries that URL.
          # @todo A push after a hand-started session began makes it match neither goal, so its
          #   note stays at "is running" and the next scan posts a second note:
          #   https://gitlab.com/gitlab-org/gitlab/-/issues/647096
          def scan_session_ids(merge_request, ids)
            head_pipeline_goal = merge_request.head_pipeline_id &&
              Gitlab::Routing.url_helpers.project_pipeline_url(merge_request.project, merge_request.head_pipeline_id)

            ::Ai::DuoWorkflows::Workflow.for_project(merge_request.project)
              .with_workflow_definition(Definition::REFERENCE)
              .where(goal: [merge_request.iid.to_s, head_pipeline_goal].compact)
              .id_in(ids).limit(CANDIDATE_NOTES).pluck(:id)
          end

          def note_workflow_id(note)
            note.note.to_s[NOTE_WORKFLOW_ID, 1].to_i
          end

          def text(workflow)
            state = state_text(state_for(workflow.status_name))
            links = link_arguments(workflow).values.compact_blank
            # The marker and the newline sit outside the translated string, so a translator
            # never sees the HTML comment.
            "#{marker(workflow)}\n" + format(s_('BLScanStatus|%{state} %{links}'),
              state: state, links: links.join(' '))
          end

          def marker(workflow)
            "#{MARKER_PREFIX}#{workflow.id}#{MARKER_SUFFIX}"
          end

          def link_arguments(workflow)
            job_url = workflow.last_workload&.logs_url

            {
              session: format(s_('BLScanStatus|[session](%{url})'),
                url: "#{Gitlab::Routing.url_helpers.project_automate_agent_sessions_url(workflow.project)}/#{workflow.id}"),
              job: (format(s_('BLScanStatus|[job](%{url})'), url: job_url) if job_url)
            }
          end

          def state_text(state)
            {
              queued: s_('BLScanStatus|Business logic security scan is queued.'),
              running: s_('BLScanStatus|Business logic security scan is running.'),
              finished: s_('BLScanStatus|Business logic security scan finished.'),
              failed: s_('BLScanStatus|Business logic security scan failed.'),
              stopped: s_('BLScanStatus|Business logic security scan was stopped.')
            }.fetch(state)
          end

          def state_for(status_name)
            return :queued if status_name.to_sym == :created
            return status_name.to_sym if %i[finished failed stopped].include?(status_name.to_sym)

            :running
          end
        end
      end
    end
  end
end
