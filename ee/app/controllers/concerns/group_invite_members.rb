# frozen_string_literal: true

module GroupInviteMembers
  private

  def invite_members(group, invite_source:)
    emails = emails_param[:emails]&.compact_blank
    return if emails.blank?

    invite_params = {
      source: group,
      user_id: emails.join(','),
      access_level: Gitlab::Access::DEVELOPER,
      invite_source: invite_source
    }

    result = Members::CreateService.new(current_user, invite_params).execute

    return unless result[:status] == :success

    ::Gitlab::Tracking.event(self.class.name, 'invite_members', label: 'new_group_form', user: current_user)
  end

  def emails_param
    params.require(:group).permit(emails: [])
  end
end
