# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::OmniauthCallbacksController, :aggregate_failures, feature_category: :system_access do
  include LoginHelpers
  include SessionHelpers

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:saml_provider) { create(:saml_provider, group: group) }

  let(:password) { User.random_password }
  let(:existing_user) { create(:user, password: password) }
  let(:extern_uid) { 'group-saml-uid' }
  let(:saml_response) { instance_double(OneLogin::RubySaml::Response, in_response_to: nil, session_expires_at: nil) }
  let(:callback_path) { "/groups/#{group.path}/-/saml/callback" }
  let(:sso_path) { sso_group_saml_providers_path(group) }

  let(:valid_challenge) { 'a' * 64 }
  let(:sign_in_path_with_challenge) { new_user_session_path(login_challenge: valid_challenge, client_id: 'test-app') }
  let(:iam_redirect_url) { "https://iam.example.com/oauth2/authorize?login_verifier=#{'b' * 64}" }
  let(:accept_service) do
    instance_double(
      Authn::IamService::AcceptLoginChallengeService,
      execute: ServiceResponse.success(payload: { redirect_to: iam_redirect_url })
    )
  end

  let!(:original_omniauth_auth) do
    mock_auth_hash(:group_saml, extern_uid, existing_user.email, response_object: saml_response)
  end

  around do |example|
    with_omniauth_full_host { example.run }
  end

  before do
    stub_licensed_features(group_saml: true)
    allow(Devise).to receive(:omniauth_providers).and_return([:group_saml])
    stub_feature_flags(iam_svc_login: true)
    allow(Authn::IamAuthService).to receive(:enabled?).and_return(true)
    allow(Authn::IamService::AcceptLoginChallengeService).to receive(:new).and_return(accept_service)
  end

  after do
    Rails.application.env_config['omniauth.auth'] = original_omniauth_auth
  end

  def hit_email_collision
    post callback_path

    expect(response).to redirect_to(sign_in_path_with_challenge)
    expect(flash[:notice]).to eq(
      s_("SAML|There is already a GitLab account associated with this email address. " \
        "Sign in with your existing credentials to connect your organization's account")
    )
  end

  def sign_in_with_password
    get response.location
    post user_session_path(user: { login: existing_user.username, password: password })
  end

  def authorize_on_sso_page
    allow(Gitlab::Auth::Saml::OriginValidator).to receive(:new)
      .and_return(instance_double(Gitlab::Auth::Saml::OriginValidator, gitlab_initiated?: true))

    post callback_path
  end

  context 'with a pending IAM login challenge' do
    before do
      get new_user_session_path, params: { login_challenge: valid_challenge, client_id: 'test-app' }
    end

    it 'holds the challenge at sign-in and lands on the group SSO page' do
      hit_email_collision
      sign_in_with_password

      expect(request.env['warden']).to be_authenticated
      expect(response).to redirect_to(sso_path)
      expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)
      expect(session[:login_challenge]).to eq(valid_challenge)
    end

    it 'accepts the challenge with the fresh sign-in time after the user authorizes the link', :freeze_time do
      existing_user.update_column(:current_sign_in_at, 2.days.ago)

      hit_email_collision
      sign_in_with_password

      expect { authorize_on_sso_page }.to change { existing_user.identities.count }.by(1)
      expect(response).to redirect_to(iam_redirect_url)
      expect(Authn::IamService::AcceptLoginChallengeService).to have_received(:new)
        .with(challenge: valid_challenge, user: existing_user, client_id: 'test-app', signed_in_at: Time.current)
      expect(session[:login_challenge]).to be_nil
      expect(session[:login_challenge_signed_in_at]).to be_nil
    end

    it 'accepts the challenge when the link fails after the user authorizes it' do
      identity = create(:identity, user: existing_user, provider: :group_saml, saml_provider: saml_provider,
        extern_uid: 'other-uid')

      hit_email_collision
      sign_in_with_password
      mock_auth_hash(:group_saml, extern_uid, generate(:email), response_object: saml_response)
      authorize_on_sso_page

      expect(response).to redirect_to(iam_redirect_url)
      expect(flash[:alert]).to be_nil
      expect(identity.reload.extern_uid).to eq('other-uid')
    end

    context 'when IAM rejects the accept after the link fails' do
      let(:accept_service) do
        instance_double(
          Authn::IamService::AcceptLoginChallengeService,
          execute: ServiceResponse.error(message: 'unavailable', reason: :service_unavailable)
        )
      end

      it 'falls back to the root page with the SAML alert' do
        create(:identity, user: existing_user, provider: :group_saml, saml_provider: saml_provider,
          extern_uid: 'other-uid')

        hit_email_collision
        sign_in_with_password
        mock_auth_hash(:group_saml, extern_uid, generate(:email), response_object: saml_response)
        authorize_on_sso_page

        expect(response).to redirect_to(root_path)
        saml_alert = format(
          s_("GroupSAML|%{group_name} SAML authentication failed: %{message}"), group_name: group.name, message: ''
        )
        expect(flash[:alert]).to start_with(saml_alert)
        expect(session[:login_challenge]).to be_nil
      end
    end

    it 'holds the challenge when the user signs in with another OmniAuth provider instead', :freeze_time,
      :with_current_organization do
      existing_user.update_column(:current_sign_in_at, 2.days.ago)
      hit_email_collision
      create(:identity, provider: 'jwt', extern_uid: 'jwt-uid', user: existing_user)
      mock_auth_hash('jwt', 'jwt-uid', existing_user.email)

      get user_jwt_omniauth_callback_path

      expect(request.env['warden']).to be_authenticated
      expect(response).to redirect_to(sso_path)
      expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)

      mock_auth_hash(:group_saml, extern_uid, existing_user.email, response_object: saml_response)
      authorize_on_sso_page

      expect(response).to redirect_to(iam_redirect_url)
      expect(Authn::IamService::AcceptLoginChallengeService).to have_received(:new)
        .with(challenge: valid_challenge, user: existing_user, client_id: 'test-app', signed_in_at: Time.current)
    end

    it 'holds the challenge for a different account that signs in after the collision' do
      other_user = create(:user, password: password)

      hit_email_collision
      get response.location
      post user_session_path(user: { login: other_user.username, password: password })

      expect(response).to redirect_to(sso_path)
      expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)

      get sign_in_path_with_challenge

      expect(response).to redirect_to(iam_redirect_url)
      expect(Authn::IamService::AcceptLoginChallengeService).to have_received(:new)
        .with(challenge: valid_challenge, user: other_user, client_id: 'test-app', signed_in_at: kind_of(Time))
    end

    it 'accepts the challenge at once when the next group SAML sign-in succeeds' do
      hit_email_collision
      create(:group_saml_identity, user: existing_user, saml_provider: saml_provider, extern_uid: extern_uid)

      post callback_path

      expect(request.env['warden']).to be_authenticated
      expect(response).to redirect_to(iam_redirect_url)
    end

    context 'when the user has two-factor authentication' do
      let(:existing_user) { create(:user, :two_factor, password: password) }

      it 'holds the challenge after the OTP step' do
        hit_email_collision
        sign_in_with_password

        expect(response).to have_gitlab_http_status(:ok)

        post user_session_path(user: { otp_attempt: existing_user.reload.current_otp })

        expect(request.env['warden']).to be_authenticated
        expect(response).to redirect_to(sso_path)
        expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)
      end
    end
  end

  describe 'email verification code sign-in', :clean_gitlab_redis_sessions do
    it 'holds the challenge once, so the group SSO page can accept it', :freeze_time do
      stub_session(session_data: {
        verifies_with_email_user_id: existing_user.id,
        login_challenge: valid_challenge,
        login_challenge_client_id: 'test-app',
        group_saml_link_login_challenge: valid_challenge,
        'redirect_return_to' => sso_path
      })
      existing_user.update!(
        current_sign_in_at: 2.days.ago,
        email_otp_last_sent_at: Time.current,
        email_otp: Devise.token_generator.digest(User, existing_user.email, 'token')
      )

      post user_session_path(user: { verification_token: 'token' }),
        headers: { 'X-Requested-With' => 'XMLHttpRequest', 'Accept' => 'application/json' }

      expect(json_response).to eq('status' => 'success', 'redirect_path' => sso_path)
      expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)

      get sign_in_path_with_challenge

      expect(response).to redirect_to(iam_redirect_url)
      expect(Authn::IamService::AcceptLoginChallengeService).to have_received(:new)
        .with(challenge: valid_challenge, user: existing_user, client_id: 'test-app', signed_in_at: Time.current)
    end
  end

  it 'accepts a later challenge at sign-in when an abandoned collision left its marker' do
    get new_user_session_path, params: { login_challenge: 'c' * 64 }
    post callback_path

    expect(session[:group_saml_link_login_challenge]).to eq('c' * 64)

    get sign_in_path_with_challenge
    post user_session_path(user: { login: existing_user.username, password: password })

    expect(response).to redirect_to(iam_redirect_url)
    expect(Authn::IamService::AcceptLoginChallengeService).to have_received(:new)
      .with(challenge: valid_challenge, user: existing_user, client_id: 'test-app', signed_in_at: nil)
  end

  it 'clears a sign-in time held by an earlier link flow', :clean_gitlab_redis_sessions do
    stub_session(session_data: { login_challenge: valid_challenge, login_challenge_signed_in_at: 1.day.ago.iso8601(6) })

    post callback_path

    expect(session[:group_saml_link_login_challenge]).to eq(valid_challenge)
    expect(session[:login_challenge_signed_in_at]).to be_nil
  end

  it 'keeps the bare sign-in redirect when no challenge is pending' do
    post callback_path

    expect(response).to redirect_to(new_user_session_path)
    expect(session[:group_saml_link_login_challenge]).to be_nil
  end

  context 'when IAM login is turned off' do
    before do
      get new_user_session_path, params: { login_challenge: valid_challenge }
      stub_feature_flags(iam_svc_login: false)
    end

    it 'keeps the bare sign-in redirect and accepts nothing' do
      post callback_path

      expect(response).to redirect_to(new_user_session_path)

      sign_in_with_password

      expect(response).to redirect_to(sso_path)
      expect(Authn::IamService::AcceptLoginChallengeService).not_to have_received(:new)
    end
  end
end
