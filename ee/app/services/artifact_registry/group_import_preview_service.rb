# frozen_string_literal: true

module ArtifactRegistry
  # Previews a one-time import of a group's members into Artifact Central roles:
  # one row per member per resource, with the role the import would grant or why it skips the row.
  # Roles never follow membership after the import (ADR-021), so nothing here syncs.
  class GroupImportPreviewService < BaseService
    include RoleLookupGuard

    # Matches the ArtifactCentralRoleBulkGrant cap, Types::BaseArgument::MAX_ARRAY_SIZE.
    MAX_ASSIGNMENTS = 1_000
    # Bounds how many IAM pages the repository role read may drain.
    MAX_IAM_PAGES = 20
    # Runs in Puma, so the repository role read stops paging past this budget.
    MAX_IAM_RUNTIME = 10.seconds
    GRANTABLE_ROLES = %i[artifact_viewer artifact_contributor artifact_manager].freeze

    Row = Struct.new(:user, :access_level, :resource_id, :existing_role, :proposed_role, :skip_reason,
      keyword_init: true)

    LookupFailed = Class.new(StandardError) do
      attr_reader :response

      def initialize(response)
        @response = response
        super(response.message)
      end
    end

    def self.limit_exceeded_message
      format(s_('ArtifactRegistry|An import can cover at most %{limit} role assignments. ' \
        'Pick a subgroup or fewer repositories.'), limit: MAX_ASSIGNMENTS)
    end

    def initialize(current_user:, organization:, group:, resource_ids:, role: nil)
      @current_user = current_user
      @organization = organization
      @group = group
      # IAM only accepts canonical lowercase ids.
      @resource_ids = resource_ids.map { |resource_id| resource_id.to_s.downcase }.uniq
      @role = role
    end

    def execute
      refusal = role_lookup_error || access_error || input_error || resource_error
      return refusal if refusal

      # resource_ids is never empty here: input_error returns before this point.
      member_limit = MAX_ASSIGNMENTS / resource_ids.size
      row_bound = member_limit * group.self_and_ancestor_ids.size
      over_limit = success([], (member_limit + 1) * resource_ids.size)
      return over_limit if member_rows_exceed?(row_bound)

      # A user can have several member rows, so the cap counts users. DISTINCT ON returns
      # no more rows than member_rows_exceed? counted, so this light read sees every row.
      rows = members.pluck_ids_user_ids_and_access_levels(row_bound + 1)
      memberships = highest_membership_per_user(rows)
      return over_limit if rows.size > row_bound || memberships.size > member_limit

      success(build_rows(memberships), memberships.size * resource_ids.size)
    rescue LookupFailed => e
      e.response
    end

    private

    attr_reader :group, :resource_ids, :role

    alias_method :submitted_resource_ids, :resource_ids

    def access_error
      unless group.organization_id == organization.id && Ability.allowed?(current_user, :read_group_member, group)
        return error(not_found_message, reason: :not_found)
      end

      check = AccessManagerCheckService.new(current_user: current_user, organization: organization)
      return if check.execute
      return error(iam_error_message(:unavailable), reason: :unavailable) if check.iam_failed?

      error(not_found_message, reason: :not_found)
    end

    def input_error
      return invalid_request(s_('ArtifactRegistry|At least one resource is required.')) if resource_ids.empty?

      if role && GRANTABLE_ROLES.exclude?(role)
        return invalid_request(s_('ArtifactRegistry|An import can grant at most the Artifact Manager role.'))
      end

      return if artifact_registry_namespace_id

      invalid_request(s_('ArtifactRegistry|Artifact Central is not available for this organization.'))
    end

    def resource_error
      return if resource_ids.all? { |id| ::Gitlab::UUID.v7?(id) } &&
        resource_ids.exclude?(organization.uuid) &&
        verification_failures.empty?

      error(s_('ArtifactRegistry|Resource could not be found.'), reason: :not_found)
    # ArgumentError comes from the client's own input guards.
    rescue ::ArtifactRegistry::Client::Error, ArgumentError => e
      Gitlab::ErrorTracking.track_exception(e)
      error(iam_error_message(:unavailable), reason: :unavailable)
    end

    def invalid_request(message)
      error(message, reason: :invalid_request)
    end

    def members
      group_members.distinct_on_user_with_max_access_level(group)
    end

    # @note Filters state and expiry before the DISTINCT ON, so an expired or awaiting higher
    #   membership cannot hide a valid lower one. Matches GroupMembersFinder's Minimal Access rule.
    def group_members
      rows = GroupMember.non_request.of_groups(group.self_and_ancestor_ids).active_state.not_expired
      group.minimal_access_role_allowed? ? rows : rows.non_minimal_access
    end

    # @note Each user or invite email has at most one row per group, so rows are at most depth times entries.
    #   More rows than that bound means more than member_limit entries, without the DISTINCT ON sort.
    def member_rows_exceed?(bound)
      group_members.limit(bound + 1).count > bound
    end

    # @note An accepted email invite keeps its invite_email, so DISTINCT ON (user_id, invite_email)
    #   can return a user twice. The bulk grant refuses duplicate pairs, so keep one row per user.
    def highest_membership_per_user(rows)
      invites, memberships = rows.partition { |_id, user_id, _access_level| user_id.nil? }

      memberships.group_by(&:second).values.map { |user_rows| user_rows.max_by(&:third) }
        .concat(invites)
    end

    def build_rows(memberships)
      memberships = memberships.sort_by { |id, user_id, _access_level| [user_id ? 0 : 1, user_id.to_i, id] }
      users = User.id_in(memberships.filter_map(&:second)).index_by(&:id)
      candidates = users.values.select(&:active?).reject(&:bot?)
      organization_member_ids =
        ::Organizations::OrganizationUser.member_ids_among(organization, candidates.map(&:id)).to_set
      # Owners hold organization_admin on the organization itself, above every Artifact Central role.
      owner_ids = ::Organizations::OrganizationUser.owner_user_ids(organization).to_set & organization_member_ids
      lookup_ids = organization_member_ids - owner_ids
      namespace_roles = namespace_roles_for(lookup_ids)
      repository_roles = repository_roles_for(lookup_ids)

      memberships.flat_map do |_id, user_id, access_level|
        resource_ids.map do |resource_id|
          existing = existing_role(user_id, resource_id, namespace_roles, repository_roles)
          row_for(users[user_id], access_level, resource_id, existing, organization_member_ids, owner_ids)
        end
      end
    end

    def row_for(user, access_level, resource_id, existing, organization_member_ids, owner_ids)
      proposed = role || mapped_role(access_level)
      skip_reason =
        if user.nil? then :invite
        elsif user.bot? then :bot
        elsif !user.active? then :blocked
        elsif organization_member_ids.exclude?(user.id) then :not_in_organization
        elsif owner_ids.include?(user.id) then :organization_owner
        elsif proposed.nil? then :no_mapped_role
        # A grant replaces the role a user holds, so this skip keeps an import from demoting anyone.
        elsif existing && rank(existing) >= rank(proposed) then :has_equal_or_higher_role
        end

      Row.new(user: user, access_level: access_level, resource_id: resource_id, existing_role: existing,
        proposed_role: (proposed unless skip_reason), skip_reason: skip_reason)
    end

    def mapped_role(access_level)
      if access_level >= ::Gitlab::Access::MAINTAINER
        :artifact_manager
      elsif access_level >= ::Gitlab::Access::DEVELOPER
        :artifact_contributor
      elsif access_level >= ::Gitlab::Access::GUEST
        :artifact_viewer
      end
    end

    # @note A repository also answers to the namespace role, so the user holds the higher of the two there.
    def existing_role(user_id, resource_id, namespace_roles, repository_roles)
      [namespace_roles[user_id], repository_roles[[user_id, resource_id]]].compact.max_by { |key| rank(key) }
    end

    def rank(role_key)
      Roles::KEYS.index(role_key)
    end

    def namespace_roles_for(user_ids)
      user_ids.each_slice(LookupInheritedRolesService::MAX_ASSIGNEES).each_with_object({}) do |ids, roles|
        result = LookupInheritedRolesService.new(
          current_user: current_user, organization: organization, assignee_ids: ids
        ).execute
        raise LookupFailed, result if result.error?

        result.payload[:inherited_roles].each { |id, key| roles[id.to_i] = key if key }
      end
    end

    # @note One paged read over every chosen repository rather than one read per repository.
    def repository_roles_for(user_ids)
      repository_ids = resource_ids - [artifact_registry_namespace_id]
      return {} if repository_ids.empty? || user_ids.empty?

      service = LookupRoleAssignmentsService.new(
        current_user: current_user, organization: organization, resource_ids: repository_ids,
        page_size: LookupRoleAssignmentsService::MAX_PAGE_SIZE, timeout: READ_TIMEOUT_SECONDS
      )

      limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_IAM_RUNTIME)
      roles = {}
      page_token = nil
      MAX_IAM_PAGES.times do
        result = service.execute(page_after: page_token)
        raise LookupFailed, result if result.error?

        result.payload[:role_assignments].each do |relationship|
          user_id = relationship.subject&.identity&.local_id.to_i
          key = Roles.name_for(relationship.role&.id)
          roles[[user_id, relationship.object.id]] = key if key && user_ids.include?(user_id)
        end

        page_token = result.payload[:next_page_token].presence
        return roles unless page_token
        raise LookupFailed, error(iam_error_message(:timeout), reason: :timeout) if limiter.over_time?
      end

      raise LookupFailed, invalid_request(s_('ArtifactRegistry|Too many role assignments to preview.'))
    end

    def success(rows, assignment_count)
      ServiceResponse.success(payload: {
        rows: rows,
        assignment_count: assignment_count,
        limit_exceeded: assignment_count > MAX_ASSIGNMENTS
      })
    end
  end
end
