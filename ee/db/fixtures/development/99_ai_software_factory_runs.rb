# frozen_string_literal: true

# Seeds ai_software_factory_runs so migrations touching it are exercised by
# db:migrate:multi-version-upgrade (tables without seed data are never covered).
#
# One run carries every attribution. A second run has none, the shape of a run whose user or factory version
# was deleted.
class Gitlab::Seeder::AiSoftwareFactoryRuns # rubocop:disable Style/ClassAndModuleChildren -- seeder convention
  FACTORY_DEFINITION = {
    'schema' => 2,
    'name' => 'Seeded factory',
    'stages' => {},
    'system' => { 'definition_version' => 1 },
    'yaml_definition' => "schema: 2\nname: Seeded factory\n"
  }.freeze

  def seed!
    @admin = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin
    @project = Project.order(:id).first
    return warn "\nSkipping ai_software_factory_runs seeds: no project available" unless @project

    seed_run(
      user_id: @admin.id,
      ai_catalog_item_version_id: item_version.id,
      factory_definition_version: 1
    )
    seed_run(user_id: nil, ai_catalog_item_version_id: nil, factory_definition_version: nil)
  end

  private

  def seed_run(attributes)
    attributes = attributes.merge(project_id: @project.id)

    if Ai::SoftwareFactory::Run.exists?(attributes)
      puts "\nai_software_factory_runs: already seeded"
    else
      Ai::SoftwareFactory::Run.create!(attributes)
      puts "\nai_software_factory_runs: inserted 1 run"
    end
  end

  def item_version
    (Ai::Catalog::Item.software_factory_for(@project) || create_item).latest_version
  end

  def create_item
    item = Ai::Catalog::Item.new(
      item_type: Ai::Catalog::Item::SOFTWARE_FACTORY_TYPE,
      organization: @project.organization,
      project: @project,
      name: 'Seeded factory',
      description: 'Seeded Software Factory',
      visibility: :private
    )
    item.build_new_version(
      version: '1.0.0', schema_version: 1, definition: FACTORY_DEFINITION, release_date: Time.current,
      created_by: @admin
    )
    item.save!
    item
  end
end

Gitlab::Seeder.quiet do
  puts "\nGenerating ai_software_factory_runs"

  Gitlab::Seeder::AiSoftwareFactoryRuns.new.seed!
end
