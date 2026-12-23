# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AcceptsIamLoginChallenge, feature_category: :system_access do
  controller(ActionController::Base) do
    include AcceptsIamLoginChallenge

    def index
      render plain: identity_link_pending?.to_s
    end
  end

  let(:challenge) { 'a' * 64 }

  describe '#identity_link_pending?' do
    it 'is not pending without a challenge, even with no group SAML marker' do
      get :index

      expect(response.body).to eq('false')
    end

    it 'is pending while the group SAML marker matches the challenge' do
      session[:login_challenge] = challenge
      session[:group_saml_link_login_challenge] = challenge

      get :index

      expect(response.body).to eq('true')
    end

    it 'is not pending once the challenge is held' do
      session[:login_challenge] = challenge
      session[:group_saml_link_login_challenge] = challenge
      session[:login_challenge_signed_in_at] = Time.current.iso8601(6)

      get :index

      expect(response.body).to eq('false')
    end
  end
end
