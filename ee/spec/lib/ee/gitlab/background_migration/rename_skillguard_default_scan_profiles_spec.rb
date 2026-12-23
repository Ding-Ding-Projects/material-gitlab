# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundMigration::RenameSkillguardDefaultScanProfiles,
  feature_category: :security_asset_inventories do
  let(:profiles_table) { table(:security_scan_profiles, database: :sec) }
  let(:profiles_projects_table) { table(:security_scan_profiles_projects, database: :sec) }
  let(:statuses_table) { table(:security_scan_profile_project_statuses, database: :sec) }

  let(:skillguard_type) { 6 }
  let(:old_name) { 'SkillGuard (default)' }
  let(:new_name) { 'Skill Analyzer (default)' }

  let(:migration_instance) do
    described_class.new(
      start_cursor: [profiles_table.minimum(:id)],
      end_cursor: [profiles_table.maximum(:id)],
      batch_table: :security_scan_profiles,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: SecApplicationRecord.connection
    )
  end

  subject(:perform_migration) { migration_instance.perform }

  def create_profile(namespace_id:, name:, scan_type: skillguard_type, deleted_at: nil, gitlab_recommended: true)
    profiles_table.create!(
      namespace_id: namespace_id, scan_type: scan_type, name: name, deleted_at: deleted_at,
      gitlab_recommended: gitlab_recommended
    )
  end

  def attach_projects(profile, project_ids)
    project_ids.each do |project_id|
      profiles_projects_table.create!(project_id: project_id, security_scan_profile_id: profile.id)
      statuses_table.create!(project_id: project_id, security_scan_profile_id: profile.id)
    end
  end

  it 'renames the default profile and keeps its project attachments' do
    profile = create_profile(namespace_id: 1, name: old_name)
    attach_projects(profile, [11, 12])

    perform_migration

    expect(profile.reload.name).to eq(new_name)
    expect(profiles_projects_table.where(security_scan_profile_id: profile.id).count).to eq(2)
  end

  context 'when the namespace already has a profile with the new name' do
    let!(:old_profile) { create_profile(namespace_id: 1, name: old_name) }
    let!(:new_profile) { create_profile(namespace_id: 1, name: 'skill analyzer (DEFAULT)') }

    before do
      attach_projects(old_profile, [11, 12, 13])
      attach_projects(new_profile, [14])
    end

    it 'drops the old profile and detaches its projects, leaving the surviving profile intact', :aggregate_failures do
      stub_const("EE::#{described_class}::CHILD_ROWS_DELETE_BATCH_SIZE", 2)

      perform_migration

      expect(profiles_table.where(id: old_profile.id)).to be_empty
      expect(profiles_projects_table.where(security_scan_profile_id: old_profile.id)).to be_empty
      expect(statuses_table.where(security_scan_profile_id: old_profile.id)).to be_empty
      expect(statuses_table.where(security_scan_profile_id: new_profile.id).count).to eq(1)
      expect(new_profile.reload.name).to eq('skill analyzer (DEFAULT)')
      expect(profiles_projects_table.where(security_scan_profile_id: new_profile.id).pluck(:project_id)).to eq([14])
    end
  end

  context 'when the old and new profiles are in the same batch together with a renamable one' do
    it 'resolves each namespace independently without violating the unique index', :aggregate_failures do
      old_with_collision = create_profile(namespace_id: 1, name: old_name)
      create_profile(namespace_id: 1, name: new_name)
      old_without_collision = create_profile(namespace_id: 2, name: old_name)

      expect { perform_migration }.not_to raise_error

      expect(profiles_table.where(id: old_with_collision.id)).to be_empty
      expect(old_without_collision.reload.name).to eq(new_name)
      expect(profiles_table.where(namespace_id: 1, scan_type: skillguard_type).pluck(:name)).to eq([new_name])
    end
  end

  context 'when the only profile with the new name is soft-deleted' do
    it 'renames the old profile and leaves the soft-deleted one alone', :aggregate_failures do
      deleted = create_profile(namespace_id: 1, name: new_name, deleted_at: Time.current)
      old_profile = create_profile(namespace_id: 1, name: old_name)

      perform_migration

      expect(old_profile.reload.name).to eq(new_name)
      expect(profiles_table.find(deleted.id).deleted_at).not_to be_nil
    end
  end

  it 'does not touch soft-deleted old profiles' do
    deleted = create_profile(namespace_id: 1, name: old_name, deleted_at: Time.current)

    perform_migration

    expect(deleted.reload.name).to eq(old_name)
  end

  it 'does not touch custom-named, user-created or other scan type profiles', :aggregate_failures do
    custom = create_profile(namespace_id: 1, name: 'My SkillGuard')
    user_created = create_profile(namespace_id: 2, name: old_name, gitlab_recommended: false)
    other_type = create_profile(namespace_id: 3, name: old_name, scan_type: 0)

    perform_migration

    expect(custom.reload.name).to eq('My SkillGuard')
    expect(user_created.reload.name).to eq(old_name)
    expect(other_type.reload.name).to eq(old_name)
  end

  it 'does not affect other namespaces when one has a collision', :aggregate_failures do
    create_profile(namespace_id: 1, name: new_name)
    create_profile(namespace_id: 1, name: old_name)
    other = create_profile(namespace_id: 2, name: old_name)
    other_untouched = create_profile(namespace_id: 3, name: new_name)

    perform_migration

    expect(other.reload.name).to eq(new_name)
    expect(other_untouched.reload.name).to eq(new_name)
  end

  it 'does not drop when the new name is only used by another scan type or another namespace', :aggregate_failures do
    old_profile = create_profile(namespace_id: 1, name: old_name)
    create_profile(namespace_id: 1, name: new_name, scan_type: 0)
    create_profile(namespace_id: 2, name: new_name)

    perform_migration

    expect(old_profile.reload.name).to eq(new_name)
  end

  it 'finds a collision outside the processed range' do
    new_profile = create_profile(namespace_id: 1, name: new_name)
    old_profile = create_profile(namespace_id: 1, name: old_name)

    described_class.new(
      start_cursor: [old_profile.id], end_cursor: [old_profile.id], batch_table: :security_scan_profiles,
      batch_column: :id, sub_batch_size: 2, pause_ms: 0, connection: SecApplicationRecord.connection
    ).perform

    expect(profiles_table.pluck(:id)).to eq([new_profile.id])
  end

  it 'is idempotent when run again', :aggregate_failures do
    create_profile(namespace_id: 1, name: old_name)
    create_profile(namespace_id: 1, name: new_name)
    create_profile(namespace_id: 2, name: old_name)

    perform_migration

    expect { migration_instance.perform }.not_to change { profiles_table.order(:id).pluck(:id, :name, :updated_at) }
    expect(profiles_table.pluck(:name)).to contain_exactly(new_name, new_name)
  end
end
