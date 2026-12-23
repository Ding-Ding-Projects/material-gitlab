# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::GroupImportPreviewService, :request_store, feature_category: :artifact_registry do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:namespace_mapping) { create(:artifact_registry_namespace_mapping, organization: organization) }
  let_it_be(:current_user) { create(:user, :organization_owner, organization: organization) }
  let_it_be(:parent) { create(:group, organization: organization) }
  let_it_be(:group) { create(:group, parent: parent, organization: organization) }
  let_it_be(:guest) { create(:user, organization: organization) }
  let_it_be(:developer) { create(:user, organization: organization) }
  let_it_be(:maintainer) { create(:user, organization: organization) }

  let(:namespace_id) { namespace_mapping.ar_namespace_id }
  let(:repository_id) { Gitlab::Utils.uuid_v7 }
  let(:resource_ids) { [namespace_id] }
  let(:role) { nil }
  let(:target_group) { group }
  let(:ar_client) { instance_double(ArtifactRegistry::Client, verify_repositories: []) }
  let(:inherited_roles) { {} }
  let(:repository_assignments) { [] }

  subject(:result) do
    described_class.new(
      current_user: current_user, organization: organization, group: target_group,
      resource_ids: resource_ids, role: role
    ).execute
  end

  before_all do
    parent.add_owner(current_user)
    parent.add_maintainer(maintainer)
    group.add_developer(developer)
    group.add_guest(guest)
  end

  before do
    allow(ArtifactRegistry::Client).to receive(:new).and_return(ar_client)
    allow(ArtifactRegistry::LookupInheritedRolesService).to receive(:new) do
      instance_double(ArtifactRegistry::LookupInheritedRolesService,
        execute: ServiceResponse.success(payload: { inherited_roles: inherited_roles }))
    end
    allow(ArtifactRegistry::LookupRoleAssignmentsService).to receive(:new) do
      instance_double(ArtifactRegistry::LookupRoleAssignmentsService,
        execute: ServiceResponse.success(payload: { role_assignments: repository_assignments, next_page_token: '' }))
    end
  end

  def assignment(user, resource_id, role)
    ::Gitlab::Iam::Relationships::V1::Relationship.new(
      subject: ::Gitlab::Iam::Relationships::V1::Subject.new(
        identity: ::Gitlab::Iam::Relationships::V1::Identity.new(local_id: user.id.to_s)
      ),
      object: ::Gitlab::Iam::Relationships::V1::Object.new(id: resource_id),
      kind: :KIND_ASSIGNMENT,
      role: ::Gitlab::Iam::Relationships::V1::Role.new(id: ArtifactRegistry::Roles.uuid_for(role))
    )
  end

  def rows_by_user
    result.payload[:rows].to_h { |row| [row.user, row.to_h.slice(:resource_id, :proposed_role, :skip_reason)] }
  end

  it 'caps an import at the bulk grant limit' do
    expect(described_class::MAX_ASSIGNMENTS).to eq(Types::BaseArgument::MAX_ARRAY_SIZE)
  end

  it 'maps the GitLab role of each direct and inherited member', :aggregate_failures do
    expect(result).to be_success
    expect(result.payload).to include(assignment_count: 4, limit_exceeded: false)
    expect(rows_by_user).to eq(
      current_user => { resource_id: namespace_id, proposed_role: nil, skip_reason: :organization_owner },
      maintainer => { resource_id: namespace_id, proposed_role: :artifact_manager, skip_reason: nil },
      developer => { resource_id: namespace_id, proposed_role: :artifact_contributor, skip_reason: nil },
      guest => { resource_id: namespace_id, proposed_role: :artifact_viewer, skip_reason: nil }
    )
  end

  it 'reads the namespace roles of the members in one lookup' do
    result

    expect(ArtifactRegistry::LookupInheritedRolesService).to have_received(:new).once.with(
      current_user: current_user, organization: organization,
      assignee_ids: contain_exactly(guest.id, developer.id, maintainer.id)
    )
    expect(ArtifactRegistry::LookupRoleAssignmentsService).not_to have_received(:new)
  end

  context 'with members the import cannot grant' do
    let_it_be(:bot) { create(:user, :project_bot, organization: organization) }
    let_it_be(:blocked) { create(:user, :blocked, organization: organization) }
    let_it_be(:outsider) { create(:user, organization: create(:organization)) }
    let_it_be(:invite) { create(:group_member, :invited, :developer, group: group) }

    before_all do
      group.add_developer(bot)
      group.add_developer(blocked)
      group.add_developer(outsider)
      # Joining the group adds the user to its organization, so take that back out.
      Organizations::OrganizationUser.where(user: outsider, organization: organization).delete_all
    end

    it 'skips each with its reason', :aggregate_failures do
      expect(rows_by_user).to include(
        bot => include(skip_reason: :bot),
        blocked => include(skip_reason: :blocked),
        outsider => include(skip_reason: :not_in_organization),
        nil => include(skip_reason: :invite)
      )
      expect(result.payload[:assignment_count]).to eq(8)
    end
  end

  context 'when members already hold a role on the namespace' do
    let(:inherited_roles) do
      { developer.id.to_s => :artifact_contributor, guest.id.to_s => :artifact_admin,
        maintainer.id.to_s => :artifact_viewer }
    end

    it 'skips an equal or higher role and upgrades a lower one', :aggregate_failures do
      expect(rows_by_user).to include(
        developer => include(skip_reason: :has_equal_or_higher_role),
        guest => include(skip_reason: :has_equal_or_higher_role),
        maintainer => include(proposed_role: :artifact_manager, skip_reason: nil)
      )
      expect(result.payload[:rows].find { |row| row.user == guest }.existing_role).to eq(:artifact_admin)
    end
  end

  context 'with repositories' do
    let(:other_repository_id) { Gitlab::Utils.uuid_v7 }
    let(:resource_ids) { [repository_id, other_repository_id.upcase] }
    let(:inherited_roles) { { developer.id.to_s => :artifact_manager } }
    let(:repository_assignments) do
      [assignment(guest, repository_id, :artifact_viewer), assignment(guest, other_repository_id, :artifact_manager)]
    end

    it 'writes one row per member per repository', :aggregate_failures do
      rows = result.payload[:rows].group_by(&:user)

      expect(result.payload[:assignment_count]).to eq(8)
      expect(rows[developer].map(&:skip_reason)).to all(eq(:has_equal_or_higher_role))
      expect(rows[guest].to_h { |row| [row.resource_id, row.skip_reason] }).to eq(
        repository_id => :has_equal_or_higher_role,
        other_repository_id => :has_equal_or_higher_role
      )
      expect(rows[maintainer].map(&:proposed_role)).to all(eq(:artifact_manager))
    end

    it 'verifies the repositories and reads their roles in one lookup', :aggregate_failures do
      result

      expect(ar_client).to have_received(:verify_repositories)
        .with(namespace_id: namespace_id, repository_ids: [repository_id, other_repository_id])
      expect(ArtifactRegistry::LookupRoleAssignmentsService).to have_received(:new).once.with(
        hash_including(resource_ids: [repository_id, other_repository_id])
      )
    end

    context 'when a member holds a namespace role and a lower repository role' do
      let(:repository_assignments) { [assignment(developer, repository_id, :artifact_viewer)] }

      it 'reports the higher role as the existing one' do
        row = result.payload[:rows].find { |r| r.user == developer && r.resource_id == repository_id }

        expect(row.existing_role).to eq(:artifact_manager)
      end
    end

    context 'when a repository is not in the namespace' do
      let(:ar_client) { instance_double(ArtifactRegistry::Client, verify_repositories: [repository_id]) }

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when Artifact Central is unavailable' do
      before do
        allow(ar_client).to receive(:verify_repositories).and_raise(ArtifactRegistry::Client::UnavailableError)
      end

      it { is_expected.to be_error.and have_attributes(reason: :unavailable) }
    end

    context 'when the role lookup fails' do
      before do
        allow(ArtifactRegistry::LookupRoleAssignmentsService).to receive(:new) do
          instance_double(ArtifactRegistry::LookupRoleAssignmentsService,
            execute: ServiceResponse.error(message: 'denied', reason: :permission_denied))
        end
      end

      it { is_expected.to be_error.and have_attributes(message: 'denied', reason: :permission_denied) }
    end

    context 'when IAM returns roles the import cannot map' do
      let(:inherited_roles) { { developer.id.to_s => nil } }
      let(:repository_assignments) do
        [
          ::Gitlab::Iam::Relationships::V1::Relationship.new(
            object: ::Gitlab::Iam::Relationships::V1::Object.new(id: repository_id),
            role: ::Gitlab::Iam::Relationships::V1::Role.new(id: ArtifactRegistry::Roles.uuid_for(:artifact_admin))
          ),
          ::Gitlab::Iam::Relationships::V1::Relationship.new(
            subject: ::Gitlab::Iam::Relationships::V1::Subject.new,
            object: ::Gitlab::Iam::Relationships::V1::Object.new(id: repository_id),
            role: ::Gitlab::Iam::Relationships::V1::Role.new(id: ArtifactRegistry::Roles.uuid_for(:artifact_admin))
          ),
          assignment(guest, repository_id, :artifact_viewer).tap { |relationship| relationship.role = nil }
        ]
      end

      it 'ignores them' do
        expect(result.payload[:rows].map(&:existing_role)).to all(be_nil)
      end
    end
  end

  context 'with one role for every member' do
    let(:role) { :artifact_contributor }

    it 'proposes that role regardless of the GitLab role' do
      expect(result.payload[:rows].filter_map(&:proposed_role)).to eq(%i[artifact_contributor] * 3)
    end
  end

  context 'with a Minimal Access member' do
    let_it_be(:minimal_access) { create(:user, organization: organization) }
    let(:target_group) { parent }

    before_all do
      create(:group_member, :minimal_access, group: parent, user: minimal_access)
    end

    before do
      stub_licensed_features(minimal_access_role: true)
    end

    it 'skips the member, because no Artifact Central role maps to Minimal Access' do
      expect(rows_by_user[minimal_access])
        .to eq(resource_id: namespace_id, proposed_role: nil, skip_reason: :no_mapped_role)
    end

    context 'with one role for every member' do
      let(:role) { :artifact_viewer }

      it 'proposes that role' do
        expect(rows_by_user[minimal_access]).to include(proposed_role: :artifact_viewer, skip_reason: nil)
      end
    end
  end

  context 'with a role above Artifact Manager' do
    let(:role) { :artifact_admin }

    it { is_expected.to be_error.and have_attributes(reason: :invalid_request) }
  end

  context 'when the import is over the limit' do
    before do
      stub_const("#{described_class}::MAX_ASSIGNMENTS", 3)
    end

    it 'returns no rows and reads no roles', :aggregate_failures do
      expect(result).to be_success
      expect(result.payload).to eq(rows: [], assignment_count: 4, limit_exceeded: true)
      expect(ArtifactRegistry::LookupInheritedRolesService).not_to have_received(:new)
    end
  end

  context 'when 4 member rows over 2 groups alone prove the import is over a limit of 1' do
    before do
      stub_const("#{described_class}::MAX_ASSIGNMENTS", 1)
    end

    it 'returns a lower-bound count without loading the members', :aggregate_failures do
      expect(GroupMember).not_to receive(:pluck_ids_user_ids_and_access_levels)

      expect(result).to be_success
      expect(result.payload).to eq(rows: [], assignment_count: 2, limit_exceeded: true)
    end
  end

  context 'when a top-level group is exactly at the limit, so the row bound equals it' do
    let(:target_group) { parent }

    before do
      stub_const("#{described_class}::MAX_ASSIGNMENTS", 2)
    end

    it 'returns the full preview' do
      expect(result.payload).to include(assignment_count: 2, limit_exceeded: false)
    end
  end

  context 'when 5 member rows over 2 groups belong to 4 members, within a limit of 4' do
    before_all do
      parent.add_developer(guest)
    end

    before do
      stub_const("#{described_class}::MAX_ASSIGNMENTS", 4)
    end

    it 'returns the full preview' do
      expect(result.payload).to include(assignment_count: 4, limit_exceeded: false)
    end
  end

  context 'when 5 Minimal Access rows would exceed the row bound of 8 for 4 members and the role is not allowed' do
    before_all do
      create_list(:user, 5, organization: organization).each do |user|
        create(:group_member, :minimal_access, group: group, user: user)
      end
    end

    before do
      stub_const("#{described_class}::MAX_ASSIGNMENTS", 4)
    end

    it 'returns the full preview' do
      expect(result.payload).to include(assignment_count: 4, limit_exceeded: false)
    end
  end

  context 'with more members than one namespace role lookup takes' do
    before do
      stub_const('ArtifactRegistry::LookupInheritedRolesService::MAX_ASSIGNEES', 2)
    end

    it 'reads the namespace roles in slices', :aggregate_failures do
      expect(result).to be_success
      expect(ArtifactRegistry::LookupInheritedRolesService).to have_received(:new).twice
      expect(ArtifactRegistry::LookupInheritedRolesService).to have_received(:new)
        .with(hash_including(assignee_ids: satisfy { |ids| ids.size <= 2 })).twice
    end
  end

  context 'with members who are awaiting approval or expired' do
    let_it_be(:awaiting) { create(:user, organization: organization) }
    let_it_be(:expired) { create(:user, organization: organization) }

    before_all do
      create(:group_member, :awaiting, :developer, group: group, user: awaiting)
      group.add_developer(expired).update_column(:expires_at, 1.day.ago)
    end

    it 'leaves them out of the preview', :aggregate_failures do
      expect(rows_by_user.keys).not_to include(awaiting, expired)
      expect(result.payload[:assignment_count]).to eq(4)
    end
  end

  context 'when a member\'s highest membership is expired or awaiting but a lower one is valid' do
    let_it_be(:expired_maintainer) { create(:user, organization: organization) }
    let_it_be(:awaiting_maintainer) { create(:user, organization: organization) }

    before_all do
      # Validation refuses a direct row below an existing ancestor row, so the direct rows come first.
      group.add_developer(expired_maintainer)
      group.add_guest(awaiting_maintainer)
      parent.add_maintainer(expired_maintainer).update_column(:expires_at, 1.day.ago)
      create(:group_member, :awaiting, :maintainer, group: parent, user: awaiting_maintainer)
    end

    it 'maps the role of the valid membership', :aggregate_failures do
      expect(result.payload[:assignment_count]).to eq(6)
      expect(rows_by_user).to include(
        expired_maintainer => { resource_id: namespace_id, proposed_role: :artifact_contributor, skip_reason: nil },
        awaiting_maintainer => { resource_id: namespace_id, proposed_role: :artifact_viewer, skip_reason: nil }
      )
    end
  end

  context 'when a user joined one group through an accepted email invite and is a member of another' do
    let_it_be(:invitee) { create(:user, organization: organization) }

    before_all do
      # accept_invite! keeps invite_email, which is the state this builds.
      create(:group_member, :developer, group: parent, user: invitee, invite_email: invitee.email)
      group.add_maintainer(invitee)
    end

    it 'keeps one row for the user, with the role of the higher membership', :aggregate_failures do
      invitee_rows = result.payload[:rows].select { |row| row.user == invitee }

      expect(result.payload[:assignment_count]).to eq(5)
      expect(invitee_rows.map(&:proposed_role)).to eq([:artifact_manager])
    end

    context 'when 5 members over 6 member rows are exactly at the limit' do
      before do
        stub_const("#{described_class}::MAX_ASSIGNMENTS", 5)
      end

      it 'counts the user once and returns the full preview', :aggregate_failures do
        expect(result.payload).to include(assignment_count: 5, limit_exceeded: false)
        expect(result.payload[:rows].map(&:user))
          .to contain_exactly(current_user, maintainer, developer, guest, invitee)
      end

      context 'with a second user who joined through an accepted email invite, making 6 members over 8 member rows' do
        let_it_be(:other_invitee) { create(:user, organization: organization) }

        before_all do
          create(:group_member, :developer, group: parent, user: other_invitee, invite_email: other_invitee.email)
          group.add_maintainer(other_invitee)
        end

        before do
          # other_invitee's maintainer row sorts last, so a read bounded at the member limit + 1 drops it.
          stub_const("#{described_class}::MAX_ASSIGNMENTS", 6)
        end

        it 'reads every row and keeps each invitee once', :aggregate_failures do
          rows = result.payload[:rows].select { |row| [invitee, other_invitee].include?(row.user) }

          expect(result.payload).to include(assignment_count: 6, limit_exceeded: false)
          expect(rows.map { |row| [row.user, row.proposed_role] })
            .to contain_exactly([invitee, :artifact_manager], [other_invitee, :artifact_manager])
        end
      end
    end
  end

  context 'when the repository roles span more than one IAM page' do
    let(:resource_ids) { [repository_id] }

    let(:paging_service) { instance_double(ArtifactRegistry::LookupRoleAssignmentsService) }

    before do
      allow(ArtifactRegistry::LookupRoleAssignmentsService).to receive(:new).and_return(paging_service)
      allow(paging_service).to receive(:execute).with(page_after: nil).and_return(ServiceResponse.success(
        payload: { role_assignments: [assignment(guest, repository_id, :artifact_manager)], next_page_token: 'p2' }
      ))
      allow(paging_service).to receive(:execute).with(page_after: 'p2').and_return(ServiceResponse.success(
        payload: { role_assignments: [assignment(developer, repository_id, :artifact_viewer)], next_page_token: '' }
      ))
    end

    it 'keeps the roles read on every page', :aggregate_failures do
      rows = result.payload[:rows].index_by(&:user)

      expect(rows[guest]).to have_attributes(skip_reason: :has_equal_or_higher_role, existing_role: :artifact_manager)
      expect(rows[developer]).to have_attributes(existing_role: :artifact_viewer, proposed_role: :artifact_contributor)
      expect(paging_service).to have_received(:execute).twice
    end
  end

  context 'when the repository role read runs out of time' do
    let(:resource_ids) { [repository_id] }

    let(:paging_service) do
      instance_double(ArtifactRegistry::LookupRoleAssignmentsService,
        execute: ServiceResponse.success(payload: { role_assignments: [], next_page_token: 'more' }))
    end

    before do
      allow(ArtifactRegistry::LookupRoleAssignmentsService).to receive(:new).and_return(paging_service)
      allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |limiter|
        allow(limiter).to receive(:over_time?).and_return(true)
      end
    end

    it 'stops paging and fails closed', :aggregate_failures do
      expect(result).to be_error.and have_attributes(reason: :timeout)
      expect(paging_service).to have_received(:execute).once
      expect(ArtifactRegistry::LookupRoleAssignmentsService).to have_received(:new)
        .with(hash_including(timeout: ArtifactRegistry::BaseService::READ_TIMEOUT_SECONDS))
    end
  end

  context 'when the repository role read never reaches its last page' do
    let(:resource_ids) { [repository_id] }

    let(:paging_service) do
      instance_double(ArtifactRegistry::LookupRoleAssignmentsService,
        execute: ServiceResponse.success(payload: { role_assignments: [], next_page_token: 'more' }))
    end

    before do
      allow(ArtifactRegistry::LookupRoleAssignmentsService).to receive(:new).and_return(paging_service)
    end

    it 'stops after the page limit with an error', :aggregate_failures do
      expect(result).to be_error
      expect(result).to have_attributes(message: 'Too many role assignments to preview.', reason: :invalid_request)
      expect(paging_service).to have_received(:execute).exactly(described_class::MAX_IAM_PAGES).times
    end
  end

  context 'when the lookup of namespace roles fails' do
    before do
      allow(ArtifactRegistry::LookupInheritedRolesService).to receive(:new) do
        instance_double(ArtifactRegistry::LookupInheritedRolesService,
          execute: ServiceResponse.error(message: 'unavailable', reason: :unavailable))
      end
    end

    it { is_expected.to be_error.and have_attributes(reason: :unavailable) }
  end

  describe 'refusals' do
    context 'when the group is in another organization' do
      let(:target_group) { create(:group, organization: create(:organization)) }

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when the caller cannot manage Artifact Central access' do
      let(:current_user) { developer }

      before do
        allow_next_instance_of(ArtifactRegistry::AccessManagerCheckService) do |service|
          allow(service).to receive(:execute).and_return(false)
        end
      end

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when IAM cannot answer the access check' do
      let(:current_user) { developer }

      before do
        allow_next_instance_of(ArtifactRegistry::AccessManagerCheckService) do |service|
          allow(service).to receive_messages(execute: false, iam_failed?: true)
        end
      end

      it { is_expected.to be_error.and have_attributes(reason: :unavailable) }
    end

    context 'when the caller cannot read the group members' do
      # Organization owners can read every group's members, so no real membership gives this state.
      before do
        stub_ability(current_user, group, read_group_member: false)
      end

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when a resource is not a UUIDv7' do
      let(:resource_ids) { ['not-a-uuid'] }

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when a resource is the organization' do
      let(:resource_ids) { [organization.uuid] }

      it { is_expected.to be_error.and have_attributes(reason: :not_found) }
    end

    context 'when the organization has no Artifact Central namespace' do
      before do
        allow(organization).to receive(:artifact_registry_namespace_mapping).and_return(nil)
      end

      it { is_expected.to be_error.and have_attributes(reason: :invalid_request) }
    end

    context 'when no resource is given' do
      let(:resource_ids) { [] }

      it { is_expected.to be_error.and have_attributes(reason: :invalid_request) }
    end

    context 'when the caller is signed out' do
      let(:current_user) { nil }

      it { is_expected.to be_error.and have_attributes(reason: :signed_out) }
    end
  end
end
