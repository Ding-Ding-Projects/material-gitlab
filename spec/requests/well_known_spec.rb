# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'well-known URLs', feature_category: :shared do
  describe '/.well-known/change-password', feature_category: :system_access do
    it 'redirects to edit profile password path' do
      get('/.well-known/change-password')

      expect(response).to redirect_to(edit_user_settings_password_path)
    end
  end

  describe '/.well-known/security.txt', feature_category: :compliance_management do
    let(:action) { get('/.well-known/security.txt') }

    context 'for an authenticated user' do
      before do
        sign_in(create(:user))
      end

      it 'renders when a security txt is configured' do
        stub_application_setting security_txt_content: 'HELLO'
        action
        expect(response.body).to eq('HELLO')
      end

      it 'returns a 404 when a security txt is blank' do
        stub_application_setting security_txt_content: ''
        action
        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'returns a 404 when a security txt is nil' do
        stub_application_setting security_txt_content: nil
        action
        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'for an unauthenticated user' do
      it 'renders when a security txt is configured' do
        stub_application_setting security_txt_content: 'HELLO'
        action
        expect(response.body).to eq('HELLO')
      end

      it 'redirects to sign in' do
        stub_application_setting security_txt_content: ''
        action
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe '/.well-known/apple-app-site-association', feature_category: :mobile do
    let(:apns_settings) { { team_id: 'ABCDE12345', topic: 'com.example.app' } }

    subject(:action) { get('/.well-known/apple-app-site-association') }

    before do
      stub_config(mobile_push: { apns: apns_settings })
    end

    it 'serves the association document as JSON', :aggregate_failures do
      action

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.media_type).to eq('application/json')
      expect(response.body).to eq(Gitlab::MobileApp::AppleAppSiteAssociation.new.to_h.to_json)

      details = json_response.dig('applinks', 'details')

      expect(details.size).to eq(1)
      expect(details.first['appIDs']).to eq(['ABCDE12345.com.example.app'])
      expect(details.first['components']).to include(
        { '/' => '/*/-/merge_requests/new*', 'exclude' => true },
        { '/' => '/*/-/merge_requests/?*' }
      )
    end

    it 'lets shared caches keep the document for an hour' do
      action

      expect(response.headers['Cache-Control']).to eq('max-age=3600, public')
    end

    it 'is drawn once, at the root of the domain' do
      paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }

      expect(paths.grep(/apple-app-site-association/)).to eq(['/.well-known/apple-app-site-association'])
    end

    shared_examples 'a missing association document' do
      it 'returns a 404 and does not redirect to sign in', :aggregate_failures do
        action

        expect(response).to have_gitlab_http_status(:not_found)
        expect(response).not_to be_redirect
        expect(response.body).to be_empty
      end
    end

    context 'when no APNs team ID is configured' do
      let(:apns_settings) { { team_id: nil, topic: 'com.example.app' } }

      it_behaves_like 'a missing association document'
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(mobile_app_universal_links: false)
      end

      it_behaves_like 'a missing association document'
    end
  end
end
