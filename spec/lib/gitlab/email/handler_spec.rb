# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Email::Handler do
  let(:email) { Mail.new { body 'email' } }

  describe '.for' do
    context 'key matches the reply_key of a notification' do
      it 'picks note handler' do
        expect(described_class.for(email, '1234567890abcdef1234567890abcdef')).to be_an_instance_of(Gitlab::Email::Handler::CreateNoteHandler)
      end
    end

    context 'key matches the reply_key of a notification, along with an unsubscribe suffix' do
      it 'picks unsubscribe handler' do
        expect(described_class.for(email, '1234567890abcdef1234567890abcdef-unsubscribe')).to be_an_instance_of(Gitlab::Email::Handler::UnsubscribeHandler)
      end
    end

    it 'picks issue handler if there is no merge request prefix' do
      expect(described_class.for(email, 'project+key')).to be_an_instance_of(Gitlab::Email::Handler::CreateIssueHandler)
    end

    it 'picks merge request handler if there is merge request key' do
      expect(described_class.for(email, 'project+merge-request+key')).to be_an_instance_of(Gitlab::Email::Handler::CreateMergeRequestHandler)
    end

    it 'returns nil if no handler is found' do
      expect(described_class.for(email, '')).to be_nil
    end

    it 'returns nil if provided email is nil' do
      expect(described_class.for(nil, '')).to be_nil
    end

    context 'new issue email' do
      def handler_for(raw_email, mail_key)
        described_class.for(raw_email, mail_key)
      end

      before do
        stub_incoming_email_setting(enabled: true, address: "incoming+%{key}@incoming.example.com")
        stub_config_setting(host: 'localhost')
      end

      let(:user_email) { 'jake@example.com' }
      let(:project_id) { non_existing_record_id }
      let(:message_id) { 'some-id@example.com' }

      let(:service_desk_email) do
        <<~EMAIL
          From: Jake the Dog <#{user_email}>
          To: incoming+email-test-#{project_id}-issue-@incoming.example.com
          Message-ID: <#{message_id}>
          Subject: The message subject! @all

          Service desk stuff!
        EMAIL
      end

      let(:new_issue_email) do
        <<~EMAIL
          From: Jake the Dog <#{user_email}>
          To: incoming+gitlabhq-gitlabhq-#{project_id}-auth_token-issue@incoming.example.com
          Message-ID: <#{message_id}>
          Subject: New Issue by email

          The reply by email functionality should be extended to allow creating a new issue by email.
        EMAIL
      end

      let!(:user) { create(:user, email: user_email, incoming_email_token: 'auth_token') }

      context 'a Service Desk email' do
        it 'uses the Service Desk handler' do
          expect(handler_for(service_desk_email, 'some/project')).to be_instance_of(Gitlab::Email::Handler::ServiceDeskHandler)
        end
      end

      it 'return new issue handler' do
        expect(handler_for(new_issue_email, 'some/project+auth_token')).to be_instance_of(Gitlab::Email::Handler::CreateIssueHandler)
      end
    end
  end

  describe 'regexps are set properly' do
    let_it_be(:project) { create(:project) }
    let_it_be(:sent_notification) { create(:sent_notification, project: project) }
    let(:reply_key) { sent_notification.partitioned_reply_key }

    let(:addresses) do
      %W[
        #{reply_key}#{Gitlab::Email::Common::UNSUBSCRIBE_SUFFIX}
        #{reply_key}#{Gitlab::Email::Common::UNSUBSCRIBE_SUFFIX_LEGACY}
        #{reply_key}
        path-to-project-123-user_email_token-merge-request
        path-to-project-123-user_email_token-issue path-to-project-123-user_email_token-issue-123
        path/to/project+user_email_token path/to/project+merge-request+user_email_token some/project
      ]
    end

    before do
      allow(::ServiceDesk).to receive(:supported?).and_return(true)
    end

    it 'picks each handler at least once' do
      matched_handlers = addresses.map do |address|
        described_class.for(email, address).class
      end

      expect(matched_handlers.uniq).to match_array(described_class.handlers)
    end

    it 'can pick exactly one handler for each address' do
      addresses.each do |address|
        matched_handlers = Gitlab::Email::Handler.handlers.select do |handler|
          handler.new(email, address).can_handle?
        end

        expect(matched_handlers.count).to eq(1), "#{address} matches #{matched_handlers.count} handlers: #{matched_handlers}"
      end
    end
  end
end
