# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundMigration::RenameGranularScopePermissionDependencyProxyPackageSetting,
  feature_category: :permissions do
  let(:granular_scopes) { table(:granular_scopes) }
  let(:organization) { table(:organizations).create!(name: 'Organization', path: 'organization') }

  let!(:old_name_scope) { create_scope(%w[update_dependency_proxy_packages_setting read_package]) }
  let!(:both_names_scope) do
    create_scope(%w[update_dependency_proxy_packages_setting update_dependency_proxy_package_setting])
  end

  let!(:untouched_scope) { create_scope(%w[read_package update_package_setting]) }

  subject(:perform_migration) do
    described_class.new(
      start_cursor: [old_name_scope.id],
      end_cursor: [untouched_scope.id],
      batch_table: :granular_scopes,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: ApplicationRecord.connection
    ).perform
  end

  it 'renames update_dependency_proxy_packages_setting' do
    perform_migration

    expect(permissions_of(old_name_scope)).to match_array(%w[update_dependency_proxy_package_setting read_package])
  end

  it 'keeps the new name once' do
    perform_migration

    expect(permissions_of(both_names_scope)).to eq(%w[update_dependency_proxy_package_setting])
  end

  it 'leaves scopes without the old name untouched' do
    expect { perform_migration }.not_to change { permissions_of(untouched_scope) }
  end

  it 'resolves the new name to the raw permission the mutation checks' do
    perform_migration

    expect(Authz::GranularScope.find(old_name_scope.id).expanded_permissions)
      .to include(:update_dependency_proxy_package_setting)
  end

  def create_scope(permissions)
    granular_scopes.create!(organization_id: organization.id, permissions: permissions, access: 0)
  end

  def permissions_of(scope)
    scope.reload.permissions
  end
end
