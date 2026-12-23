# frozen_string_literal: true

module Members
  class InviteDeclinedMailerPreview < ActionMailer::Preview
    def email
      Members::InviteDeclinedMailer.with( # rubocop:disable CodeReuse/ActiveRecord -- false positive
        source: member.source, invite_email: member.invite_email, created_by: member.created_by
      ).email.message
    end

    private

    def member
      Member.with_created_by.connected_to_user.last
    end
  end
end
