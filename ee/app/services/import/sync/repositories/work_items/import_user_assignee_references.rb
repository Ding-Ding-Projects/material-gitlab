# frozen_string_literal: true

module Import
  module Sync
    module Repositories
      module WorkItems
        # Keeps the placeholder references on a record's namespace import user assignee in line with GitHub.
        # Every source user past the placeholder limit shares that one import user, so its assignee row stays
        # in place when GitHub swaps one such user for another. The references are compared against GitHub on
        # every update, not only when the assignee IDs change: a reference GitHub no longer backs would reassign
        # the row to the wrong user. When several GitHub assignees share the import user, the row has one reference,
        # for the last of them, as in the initial import.
        class ImportUserAssigneeReferences
          include Gitlab::Utils::StrongMemoize

          def initialize(repository, record:, importer:, assignee_ids_before:, assignee_ids_after:)
            @repository = repository
            @project = repository.project
            @record = record
            @importer = importer
            @assignee_ids_before = assignee_ids_before
            @assignee_ids_after = Array(assignee_ids_after)
          end

          # @note Wraps the save in a transaction with the removal of the stale references, so a failed save keeps
          #   them. The record key is read first, since the save deletes the row of a removed merge request assignee.
          def save_record
            # Resolved before the transaction, since looking up the source user can call GitHub.
            source_user_id
            # A reference still waiting in Redis would be saved after the stale ones were removed.
            ReconcileCursor.load_placeholder_references!(project, repository_id: repository.id) if record_key

            record.transaction do
              yield
              remove_stale if record_key
            end
            push_missing unless record_key && current_reference?
          end

          # @note The import user is left out of the added assignee push, since #save_record pushes it.
          def handled_user_ids
            assigned_after? ? [import_user_id] : []
          end

          private

          attr_reader :repository, :project, :record, :importer, :assignee_ids_before, :assignee_ids_after

          def remove_stale
            references.not_for_source_user(source_user_id).delete_all
          end

          def current_reference?
            source_user_id.present? && references.for_source_user(source_user_id).exists?
          end

          def references
            ::Import::SourceUserPlaceholderReference.for_placeholder_user_record(
              namespace_id: project.root_ancestor.id,
              placeholder_user_id: import_user_id,
              user_reference_column: 'user_id',
              **record_key
            )
          end

          def push_missing
            return unless source_user_id

            importer.push_assignee_placeholder_references(record, user_ids: [import_user_id])
          end

          def assigned_before?
            assignee_ids_before.present? && assignee_ids_before.include?(import_user_id)
          end
          strong_memoize_attr :assigned_before?

          def assigned_after?
            assignee_ids_after.any? && assignee_ids_after.include?(import_user_id)
          end
          strong_memoize_attr :assigned_after?

          def source_user_id
            importer.assignee_source_user_id(import_user_id) if assigned_after?
          end
          strong_memoize_attr :source_user_id

          # @note Personal namespaces map every contribution to their owner and push no references.
          def import_user_id
            root = project.root_ancestor
            root.namespace_import_user&.user_id unless root.user_namespace?
          end
          strong_memoize_attr :import_user_id

          # @note A merge request row the import user is newly assigned to is created by the save, so it has no
          #   references to compare yet.
          def record_key
            return unless assigned_before? || assigned_after?

            if record.is_a?(::Issue)
              { model: 'IssueAssignee', composite_key: { 'user_id' => import_user_id, 'issue_id' => record.id } }
            elsif assigned_before?
              assignee_id = record.merge_request_assignees.for_assignee(import_user_id).pick(:id)
              { model: 'MergeRequestAssignee', numeric_key: assignee_id }
            end
          end
          strong_memoize_attr :record_key
        end
      end
    end
  end
end
