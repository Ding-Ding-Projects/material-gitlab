# frozen_string_literal: true

# Seeds foundational_flow_opt_outs so migrations touching the table are exercised by
# db:migrate:multi-version-upgrade.
class Gitlab::Seeder::AiFoundationalFlowOptOuts # rubocop:disable Style/ClassAndModuleChildren -- seeder convention
  TABLE = 'foundational_flow_opt_outs'
  PROJECT_PATH = 'foundational-flow-opt-out-seed'

  def seed!
    item = ::Ai::Catalog::Item.foundational_flows.order(:id).first
    unless item
      ::Ai::Catalog::Flows::SeedFoundationalFlowsService.new.execute
      item = ::Ai::Catalog::Item.foundational_flows.order(:id).first
    end

    return warn "\nSkipping #{TABLE} seeds: no foundational flow available" unless item

    project = seed_project
    ::Ai::Catalog::FoundationalFlowOptOut.opt_out!(project_id: project.id, catalog_item_id: item.id)

    print '.'
  end

  private

  def seed_project
    admin = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin
    project = Project.find_by(namespace: admin.namespace, path: PROJECT_PATH)
    return project if project

    project = Sidekiq::Worker.skipping_transaction_check do
      ::Projects::CreateService.new(admin,
        name: 'Foundational Flow Opt-Out Seed',
        path: PROJECT_PATH,
        visibility_level: Gitlab::VisibilityLevel::PRIVATE,
        skip_repository: true,
        skip_wiki: true
      ).execute
    end

    raise ActiveRecord::RecordInvalid, project if !project.persisted? || project.errors.any?

    project
  end
end

Gitlab::Seeder.quiet do
  puts "\nGenerating foundational_flow_opt_outs"

  Gitlab::Seeder::AiFoundationalFlowOptOuts.new.seed!
rescue StandardError => e
  warn "\nError seeding foundational_flow_opt_outs: #{e}"
end
