# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class RoleGroupImportSkipReasonEnum < BaseEnum
      graphql_name 'ArtifactCentralRoleGroupImportSkipReason'
      description 'Reason a group import grants no role to a member on a resource.'

      value 'INVITE', value: :invite,
        description: 'Member is a pending invitation with no user.'
      value 'BOT', value: :bot,
        description: 'Member is a bot, such as a project bot or service account.'
      value 'BLOCKED', value: :blocked,
        description: 'User is blocked, banned, deactivated, or awaiting approval.'
      value 'NOT_IN_ORGANIZATION', value: :not_in_organization,
        description: 'User is not a member of the organization.'
      value 'ORGANIZATION_OWNER', value: :organization_owner,
        description: 'User owns the organization, which gives more access than any Artifact Central role.'
      value 'NO_MAPPED_ROLE', value: :no_mapped_role,
        description: 'GitLab role of the member maps to no Artifact Central role.'
      value 'HAS_EQUAL_OR_HIGHER_ROLE', value: :has_equal_or_higher_role,
        description: 'User already holds an equal or higher role on the resource, directly or on the namespace.'
    end
  end
end
