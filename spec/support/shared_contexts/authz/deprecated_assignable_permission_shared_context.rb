# frozen_string_literal: true

# Defines view_job, deprecated and replaced by read_job, and read_retired_job, deprecated
# with no replacement, so a spec does not depend on which renames are still pending.
RSpec.shared_context 'with a deprecated assignable permission' do
  let(:deprecated_permission_message) { 'The permission view_job is deprecated. Use read_job instead.' }
  let(:retired_permission_message) do
    'The permission read_retired_job is deprecated and can no longer be assigned.'
  end

  before do
    definitions = {
      view_job: ['ci_cd/job/view.yml', { replaced_by: %w[read_job], permissions: %w[read_job] }],
      read_retired_job: ['ci_cd/retired_job/read.yml', { permissions: %w[read_job] }]
    }.to_h do |name, (path, attributes)|
      definition = Authz::PermissionGroups::Assignable.new({
        name: name.to_s,
        description: 'Deprecated',
        deprecated: true,
        boundaries: %w[project group user instance],
        available_for: %w[granular_access_token],
        **attributes
      }, Rails.root.join(Authz::PermissionGroups::Assignable::BASE_PATH, path).to_s)

      [name, definition]
    end

    allow(Authz::PermissionGroups::Assignable).to receive(:all)
      .and_return(Authz::PermissionGroups::Assignable.all.merge(definitions))
  end
end
