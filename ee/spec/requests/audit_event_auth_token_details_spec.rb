# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Access token details on audit events', :api, feature_category: :audit_events do
  let_it_be(:user) { create(:user, :with_namespace) }

  before do
    stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
  end

  def ssh_key_audit_event_details
    AuditEventReader.where(event_name: 'add_ssh_key').map(&:details)
  end

  context 'when the request is authenticated with a personal access token' do
    let(:personal_access_token) { create(:personal_access_token, user: user) }

    subject(:add_ssh_key) do
      post api('/user/keys', personal_access_token: personal_access_token), params: attributes_for(:key)
    end

    it 'records the token ID and type on the audit event', :aggregate_failures do
      add_ssh_key

      expect(response).to have_gitlab_http_status(:created)
      expect(ssh_key_audit_event_details).to contain_exactly(
        a_hash_including(
          custom_message: 'Added SSH key',
          auth_token_id: personal_access_token.id,
          auth_token_type: 'PersonalAccessToken'
        )
      )
    end

    context 'when audit_event_auth_token_details is disabled' do
      before do
        stub_feature_flags(audit_event_auth_token_details: false)
      end

      it 'does not record token details', :aggregate_failures do
        add_ssh_key

        expect(response).to have_gitlab_http_status(:created)
        expect(ssh_key_audit_event_details).to contain_exactly(a_hash_including(custom_message: 'Added SSH key'))
        expect(ssh_key_audit_event_details.flat_map(&:keys)).not_to include(:auth_token_id, :auth_token_type)
      end
    end
  end

  context 'when the request is authenticated with a session' do
    before do
      login_as(user)
    end

    it 'does not record token details', :aggregate_failures do
      post user_settings_ssh_keys_path, params: { key: build(:key).attributes }

      expect(response).to have_gitlab_http_status(:found)
      expect(ssh_key_audit_event_details).to contain_exactly(a_hash_including(custom_message: 'Added SSH key'))
      expect(ssh_key_audit_event_details.flat_map(&:keys)).not_to include(:auth_token_id, :auth_token_type)
    end
  end
end
