# frozen_string_literal: true

module GitlabSubscriptions
  class UserAddOnAssignmentVersion < ApplicationRecord
    include PaperTrail::VersionConcern

    BULK_ASSIGNMENT_AUTHOR = 'Duo bulk assignment tool'

    # Bulk assignment writes versions explicitly and skips assignment callbacks.
    after_create_commit :audit_assignment_change

    scope :for_add_on_purchases, ->(add_on_purchases) { where(purchase_id: add_on_purchases) }

    private

    def audit_assignment_change
      return unless SystemDefined::AddOn::SEAT_ASSIGNABLE_DUO_ADD_ONS.include?(add_on_name)

      event_name, action = audit_event_type_and_action
      return unless event_name

      scope = audit_scope
      return unless scope

      target = User.find_by_id(user_id)
      product_name = AddOns::VARIANTS.fetch(add_on_name.to_sym).fetch(:product_name)

      ::Gitlab::Audit::Auditor.audit(
        name: event_name,
        author: audit_author,
        scope: scope,
        target: target || ::Gitlab::Audit::NullTarget.new,
        target_details: target&.name || "User #{user_id}",
        created_at: created_at,
        message: "#{action} #{product_name} seat",
        additional_details: {
          assignment_version_id: id,
          assignment_id: item_id,
          organization_id: organization_id,
          add_on_purchase_id: purchase_id,
          user_id: user_id,
          add_on_name: add_on_name,
          system_event: whodunnit.blank?
        }
      )
    rescue StandardError => e
      ::Gitlab::ErrorTracking.track_and_raise_for_dev_exception(e, assignment_version_id: id)
    end

    def audit_event_type_and_action
      case event
      when 'create' then %w[duo_seat_assigned Assigned]
      when 'destroy' then %w[duo_seat_unassigned Unassigned]
      end
    end

    def audit_scope
      return ::Gitlab::Audit::InstanceScope.new if namespace_path.blank?

      group_id = namespace_path.split('/').last
      ::Gitlab::SafeRequestStore.fetch([:duo_seat_audit_scope, organization_id, group_id]) do
        Group.find_by(id: group_id, organization_id: organization_id)
      end
    end

    def audit_author
      if whodunnit.blank? || whodunnit == BULK_ASSIGNMENT_AUTHOR
        return ::Gitlab::Audit::UnauthenticatedAuthor.new(name: whodunnit.presence || '(System)')
      end

      if whodunnit.match?(/\A\d+\z/)
        # Only the request's user instance carries the administrator who is impersonating it.
        request_user = ::Current.organization_resolver&.user
        return request_user if request_user.is_a?(User) && request_user.id.to_s == whodunnit

        User.find_by_id(whodunnit) || ::Gitlab::Audit::DeletedAuthor.new(id: whodunnit.to_i, name: 'Deleted user')
      else
        ::Gitlab::Audit::NullAuthor.new(
          id: ::Gitlab::Audit::NullAuthor::UNKNOWN_USER_AUTHOR_ID,
          name: whodunnit
        )
      end
    end
  end
end
