# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AuditEvents::BuildService, feature_category: :audit_events do
  let(:author) { build_stubbed(:author, current_sign_in_ip: '127.0.0.1') }
  let(:deploy_token) { build_stubbed(:deploy_token, user: author) }
  let(:scope) { build_stubbed(:group) }
  let(:target) { build_stubbed(:project) }
  let(:ip_address) { '192.168.8.8' }
  let(:message) { 'Added an interesting field from project Gotham' }
  let(:additional_details) { { action: :custom } }

  subject(:service) do
    described_class.new(
      author: author,
      scope: scope,
      target: target,
      message: message,
      additional_details: additional_details,
      ip_address: ip_address
    )
  end

  describe '#execute', :request_store do
    subject(:event) { service.execute }

    before do
      allow(Gitlab::RequestContext.instance).to receive(:client_ip).and_return(ip_address)
    end

    it 'sets correct attributes', :aggregate_failures do
      freeze_time do
        expect(event).to have_attributes(
          author_id: author.id,
          author_name: author.name,
          entity_id: scope.id,
          entity_type: scope.class.name)

        expect(event.details).to eq(
          author_name: author.name,
          author_class: author.class.name,
          target_id: target.id,
          target_type: target.class.name,
          target_details: target.name,
          custom_message: message,
          action: :custom)

        expect(event.ip_address).to be_nil
        expect(event.created_at).to eq(DateTime.current)
      end
    end

    context 'when IP address is not provided' do
      let(:ip_address) { nil }

      it 'uses author current_sign_in_ip' do
        expect(event.ip_address).to be_nil
      end
    end

    context 'when overriding target details' do
      subject(:service) do
        described_class.new(
          author: author,
          scope: scope,
          target: target,
          message: message,
          target_details: "This is my target details"
        )
      end

      it 'uses correct target details' do
        expect(event.target_details).to eq("This is my target details")
      end
    end

    context 'when deploy token is passed as author' do
      let(:service) do
        described_class.new(
          author: deploy_token,
          scope: scope,
          target: target,
          message: message
        )
      end

      it 'expect author to be user' do
        expect(event.author_id).to eq(-2)
        expect(event.author_name).to eq(deploy_token.name)
      end
    end

    context 'when deploy key is passed as author' do
      let(:deploy_key) { build_stubbed(:deploy_key, user: author) }

      let(:service) do
        described_class.new(
          author: deploy_key,
          scope: scope,
          target: target,
          message: message
        )
      end

      it 'expect author to be deploy key' do
        expect(event.author_id).to eq(-3)
        expect(event.author_name).to eq(deploy_key.name)
      end
    end

    context 'when author is passed as UnauthenticatedAuthor' do
      let(:service) do
        described_class.new(
          author: ::Gitlab::Audit::UnauthenticatedAuthor.new,
          scope: scope,
          target: target,
          message: message
        )
      end

      it 'sets author as unauthenticated user' do
        expect(event.author).to be_an_instance_of(::Gitlab::Audit::UnauthenticatedAuthor)
        expect(event.author_name).to eq('An unauthenticated user')
      end
    end

    context 'when the request was authenticated with an access token' do
      let(:token_info) do
        { token_id: 943, token_type: 'PersonalAccessToken', token_scopes: [:api], auth_header_type: 'bearer' }
      end

      before do
        ::Current.token_info = token_info
      end

      it 'records the token ID and type, and nothing else about the token', :aggregate_failures do
        expect(event.details).to include(auth_token_id: 943, auth_token_type: 'PersonalAccessToken')
        expect(event.details.keys).not_to include(:token_id, :token_type, :token_scopes, :auth_header_type)
      end

      context 'when the token is an OAuth access token' do
        let(:token_info) { { token_id: 512, token_type: 'OauthAccessToken', token_scopes: [:api] } }

        it 'records the token ID and type' do
          expect(event.details).to include(auth_token_id: 512, auth_token_type: 'OauthAccessToken')
        end
      end

      context 'when the additional details already set the token details' do
        let(:additional_details) { { auth_token_id: 7, auth_token_type: 'DeployToken' } }

        it 'keeps the values from the additional details' do
          expect(event.details).to include(auth_token_id: 7, auth_token_type: 'DeployToken')
        end
      end

      context 'when only the token type is known' do
        let(:token_info) { { token_type: 'CiJobToken' } }

        it 'does not record token details' do
          expect(event.details.keys).not_to include(:auth_token_id, :auth_token_type)
        end
      end

      context 'when the token is not a personal or OAuth access token' do
        let(:token_info) { { token_id: 'a-jwt-id', token_type: 'Authn::Tokens::IamOauthToken' } }

        it 'does not record token details' do
          expect(event.details.keys).not_to include(:auth_token_id, :auth_token_type)
        end
      end

      context 'when audit_event_auth_token_details is disabled' do
        before do
          stub_feature_flags(audit_event_auth_token_details: false)
        end

        it 'does not record token details' do
          expect(event.details.keys).not_to include(:auth_token_id, :auth_token_type)
        end

        it 'does not read the token info' do
          expect(::Current).not_to receive(:token_info)

          event
        end
      end
    end

    context 'when the request was not authenticated with an access token' do
      it 'does not record token details' do
        expect(event.details.keys).not_to include(:auth_token_id, :auth_token_type)
      end
    end

    context 'when attributes are missing' do
      context 'when author is missing' do
        let(:author) { nil }

        it { expect { service }.to raise_error(described_class::MissingAttributeError, "author") }
      end

      context 'when target is missing' do
        let(:target) { nil }

        it { expect { service }.to raise_error(described_class::MissingAttributeError, "target") }
      end

      context 'when message is missing' do
        let(:message) { nil }

        it { expect { service }.to raise_error(described_class::MissingAttributeError, "message") }
      end
    end

    context 'when scope is valid' do
      where(:scope_type, :event_class, :scope_column) do
        [
          [:group, ::AuditEvents::GroupAuditEvent, :group_id],
          [:project, ::AuditEvents::ProjectAuditEvent, :project_id],
          [:user, ::AuditEvents::UserAuditEvent, :user_id]
        ]
      end

      with_them do
        let(:additional_details) { { action: :custom, event_name: 'test_event' } }
        let(:scope) do
          case scope_type
          when :group then create(:group)
          when :project then create(:project)
          when :user then create(:user)
          end
        end

        it 'builds the audit event model backing the scope', :aggregate_failures do
          expect(event).to be_an_instance_of(event_class)
          expect(event.public_send(scope_column)).to eq(scope.id)
          expect(event.event_name).to eq('test_event')
        end
      end
    end

    context 'when scope is invalid' do
      context 'when user namespace is passed as scope' do
        let(:scope) { create(:user_namespace) }

        it 'raises error' do
          expect { service.execute }.to raise_error(ArgumentError, "Invalid scope class: Namespaces::UserNamespace")
        end
      end

      context 'when scope is nil' do
        let(:scope) { nil }

        it 'raises error' do
          expect { service.execute }.to raise_error(ArgumentError, "Invalid scope class: NilClass")
        end
      end
    end
  end
end
