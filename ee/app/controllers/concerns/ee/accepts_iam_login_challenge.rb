# frozen_string_literal: true

module EE
  module AcceptsIamLoginChallenge
    extend ::Gitlab::Utils::Override

    private

    override :identity_link_pending?
    def identity_link_pending?
      super || group_saml_link_pending?
    end

    def group_saml_link_pending?
      session[:login_challenge].present? &&
        session[:login_challenge_signed_in_at].nil? &&
        session[:group_saml_link_login_challenge] == session[:login_challenge]
    end
  end
end
