# frozen_string_literal: true

class BackfillAscpSecurityContextInVulnerabilities < Elastic::Migration
  include ::Search::Elastic::MigrationDatabaseBackfillHelper
  extend ::Gitlab::Utils::Override

  batch_size 30_000
  batched!
  throttle_delay 30.seconds
  retry_on_failure

  DOCUMENT_TYPE = ::Vulnerabilities::Read

  def respect_limited_indexing?
    false
  end

  def item_to_preload
    { project: :namespace }
  end

  # @note Vulnerabilities::Read#es_parent raises on a read whose project is gone, failing the
  #   whole batch inside track!. Loose foreign key cleanup of these rows is asynchronous.
  def referenceable_documents(documents)
    referenceable, orphaned = documents.partition { |document| document.project.present? }

    if orphaned.any?
      log 'Skipped vulnerability reads with no project',
        count: orphaned.size, project_ids: orphaned.map(&:project_id).uniq
    end

    referenceable
  end

  # @note es_parent reads the root ancestor, which costs a query per read under a subgroup.
  override :preload_for_serialization
  def preload_for_serialization(documents)
    namespaces = documents.map { |document| document.project.namespace }
    ::Namespaces::Preloaders::NamespaceRootAncestorPreloader.new(namespaces).execute
  end

  private

  # @note Page by finding ID so each batch reads only the next component links, not all of them.
  def document_primary_key
    :vulnerability_occurrence_id
  end

  # @note completed? takes its MAX from this relation too, so the logged documents_remaining
  #   only spans the next batch.
  def documents_after_current_id
    super.with_ascp_component_link(after_finding_id: current_id, limit: limit_per_iteration)
  end
end
