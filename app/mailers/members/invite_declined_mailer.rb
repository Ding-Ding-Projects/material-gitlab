# frozen_string_literal: true

module Members
  class InviteDeclinedMailer < ApplicationMailer
    helper EmailsHelper

    helper_method :member_source, :member_invite_email

    layout 'mailer'

    # @note Takes values instead of the member because the member is destroyed
    #   before the job runs.
    def email
      return unless valid_to_email?

      mail_with_locale(
        to: member_created_by.notification_email_for(member_source.notification_group),
        subject: EmailsHelper.subject_with_prefix_and_suffix(['Invitation declined'])
      )
    end

    private

    def valid_to_email?
      # Must always send, regardless of project/namespace configuration since it's a
      # response to the user's action.
      member_created_by.present?
    end

    def member_source
      params[:source]
    end

    def member_invite_email
      params[:invite_email]
    end

    def member_created_by
      params[:created_by]
    end
  end
end
