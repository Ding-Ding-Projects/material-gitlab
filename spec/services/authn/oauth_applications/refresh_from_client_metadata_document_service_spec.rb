# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthApplications::RefreshFromClientMetadataDocumentService,
  :use_clean_rails_memory_store_caching, :clean_gitlab_redis_rate_limiting, :freeze_time,
  feature_category: :system_access do
  include StubRequests

  let_it_be(:user) { create(:user) }
  let_it_be(:url) { 'https://client.example.com/oauth/client.json' }
  let_it_be_with_reload(:application) do
    create(:oauth_application, name: 'Example MCP client (client.example.com)', cimd_url: url, confidential: false,
      redirect_uri: 'http://127.0.0.1:33418/callback', scopes: 'mcp')
  end

  let(:client_name) { 'Example MCP client' }
  let(:redirect_uris) { ['http://127.0.0.1:33418/callback'] }
  let(:status) { 200 }
  let(:headers) { { 'Content-Type' => 'application/json' } }
  let(:document) do
    { client_id: url, client_name: client_name, redirect_uris: redirect_uris, token_endpoint_auth_method: 'none' }
  end

  let!(:document_request) do
    stub_full_request(url, port: 443).to_return(status: status, body: document.to_json, headers: headers)
  end

  let(:request) { ActionDispatch::TestRequest.create('REMOTE_ADDR' => '198.51.100.1', 'PATH_INFO' => '/oauth/authorize') }

  subject(:result) { described_class.new(application, current_user: user, request: request).execute }

  def refresh_after(duration)
    travel(duration)
    described_class.new(application.reload, current_user: user, request: request).execute
  end

  it 'returns the application after fetching the document', :aggregate_failures do
    expect(result).to be_success
    expect(result.payload[:application]).to eq(application)
    expect(document_request).to have_been_requested.once
  end

  it 'records when the document last confirmed an unchanged application, without logging an update',
    :aggregate_failures do
    allow(Gitlab::AppLogger).to receive(:info).and_call_original
    application.update_column(:updated_at, 1.day.ago)

    expect { result }.to change { application.reload.updated_at }.to(Time.current)
    expect(Gitlab::AppLogger).not_to have_received(:info)
      .with(hash_including('message' => 'Updated OAuth application from Client ID Metadata Document'))
  end

  context 'when the document changed' do
    let(:client_name) { 'Renamed MCP client' }
    let(:redirect_uris) { ['http://127.0.0.1:33418/callback', 'cursor://anysphere.cursor-mcp/oauth/callback'] }

    it 'updates the application to match', :aggregate_failures do
      expect(result).to be_success
      expect(application.reload).to have_attributes(
        name: 'Renamed MCP client (client.example.com)',
        redirect_uri: "http://127.0.0.1:33418/callback\ncursor://anysphere.cursor-mcp/oauth/callback"
      )
    end

    it 'logs who caused the update' do
      allow(Gitlab::AppLogger).to receive(:info).and_call_original

      result

      expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
        'message' => 'Updated OAuth application from Client ID Metadata Document', 'cimd_url' => url,
        'application_id' => application.id,
        'changed_attributes' => %w[name redirect_uri],
        'old_name' => 'Example MCP client (client.example.com)',
        'new_name' => 'Renamed MCP client (client.example.com)',
        'added_redirect_uris' => ['cursor://anysphere.cursor-mcp/oauth/callback'],
        'gl_organization_id' => application.organization_id, 'gl_user_id' => user.id
      )) do |payload|
        expect(payload).not_to include('removed_redirect_uris')
      end
    end
  end

  context 'when the document changed many long redirect URIs' do
    let(:redirect_uris) { Array.new(12) { |i| "https://client.example.com/#{i}/#{'a' * 200}" } }

    it 'logs at most 10 added redirect URIs, each shortened', :aggregate_failures do
      allow(Gitlab::AppLogger).to receive(:info).and_call_original

      result

      expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
        'changed_attributes' => ['redirect_uri'],
        'removed_redirect_uris' => ['http://127.0.0.1:33418/callback']
      )) do |payload|
        expect(payload['added_redirect_uris'].size).to eq(10)
        expect(payload['added_redirect_uris']).to all(have_attributes(length: 100))
        expect(payload).not_to include('old_name', 'new_name')
      end
    end
  end

  describe 'how long the document is cached' do
    using RSpec::Parameterized::TableSyntax

    where(:cache_control, :cached_for) do
      nil               | 1.hour
      'max-age=1800'    | 30.minutes
      'no-store'        | 5.minutes
      'max-age=60'      | 5.minutes
      'max-age=1000000' | 24.hours
    end

    with_them do
      let(:headers) { super().merge('Cache-Control' => cache_control).compact }

      it 'fetches again only once the cache expires', :aggregate_failures do
        result

        refresh_after(cached_for - 1.second)
        expect(document_request).to have_been_requested.once

        refresh_after(1.second)
        expect(document_request).to have_been_requested.twice
      end
    end
  end

  context 'when the document cannot be fetched' do
    let(:status) { 503 }

    it 'keeps the stored metadata and lets the client connect', :aggregate_failures do
      expect { result }.not_to change { application.reload.attributes }
      expect(result).to be_success
    end

    it 'tries again after the minimum cache duration', :aggregate_failures do
      result

      refresh_after(5.minutes - 1.second)
      expect(document_request).to have_been_requested.once

      refresh_after(1.second)
      expect(document_request).to have_been_requested.twice
    end

    context 'when the document last confirmed the application more than 7 days ago' do
      before do
        application.update_column(:updated_at, 7.days.ago - 1.second)
      end

      it 'rejects the client without changing the application', :aggregate_failures do
        expect { result }.not_to change { application.reload.attributes }
        expect(result).to be_error
        expect(result.reason).to eq(:invalid_document)
        expect(result.message).to eq(
          'Client ID Metadata Document could not be fetched and has not confirmed this client in 7 days'
        )
      end

      it 'keeps rejecting the client until the cached rejection expires', :aggregate_failures do
        expect(result).to be_error

        document_request.to_return(status: 200, body: document.to_json, headers: headers)

        expect(refresh_after(5.minutes - 1.second)).to be_error
        expect(document_request).to have_been_requested.once
        expect(refresh_after(1.second)).to be_success
      end

      it 'accepts the client again once the document is back' do
        result

        document_request.to_return(status: 200, body: document.to_json, headers: headers)

        expect(refresh_after(5.minutes)).to be_success
      end
    end

    context 'when the document last confirmed the application less than 7 days ago' do
      before do
        application.update_column(:updated_at, 7.days.ago + 1.second)
      end

      it 'keeps the stored metadata' do
        expect(result).to be_success
      end
    end
  end

  context 'when the response is not JSON' do
    before do
      stub_full_request(url, port: 443).to_return(status: 200, body: '<html>Not found</html>',
        headers: { 'Content-Type' => 'text/html' })
    end

    it 'rejects the client like an invalid document', :aggregate_failures do
      expect { result }.not_to change { application.reload.attributes }
      expect(result).to be_error
      expect(result.reason).to eq(:invalid_document)
    end
  end

  context 'when the document is no longer valid' do
    let(:document) { super().merge(client_id: 'https://other.example.com/client.json') }

    it 'rejects the client without changing the application', :aggregate_failures do
      expect { result }.not_to change { application.reload.attributes }
      expect(result).to be_error
      expect(result.reason).to eq(:invalid_document)
      expect(result.message).to eq('Client ID Metadata Document client_id does not match the document URL')
    end

    it 'logs why the client was rejected, once per rejection' do
      allow(Gitlab::AppLogger).to receive(:warn).and_call_original

      result
      refresh_after(5.minutes - 1.second)

      expect(Gitlab::AppLogger).to have_received(:warn).with(hash_including(
        'message' => 'Could not update OAuth application from Client ID Metadata Document', 'cimd_url' => url,
        'application_id' => application.id, 'error_type' => :invalid_document,
        'error_message' => 'Client ID Metadata Document client_id does not match the document URL',
        'gl_organization_id' => application.organization_id, 'gl_user_id' => user.id
      )).once
    end

    it 'keeps rejecting the client without fetching until the minimum cache duration passes', :aggregate_failures do
      result

      expect(refresh_after(5.minutes - 1.second).message)
        .to eq('Client ID Metadata Document client_id does not match the document URL')
      expect(document_request).to have_been_requested.once

      document_request.to_return(status: 200, body: document.merge(client_id: url).to_json, headers: headers)

      expect(refresh_after(1.second)).to be_success
    end
  end

  context 'when the updated application fails validation' do
    before do
      allow_next_instance_of(Authn::OauthApplications::FetchClientMetadataDocumentService) do |service|
        allow(service).to receive(:execute).and_return(
          ServiceResponse.success(payload: { client_name: client_name, redirect_uris: ['callback'], max_age: nil })
        )
      end
    end

    it 'rejects the client without saving', :aggregate_failures do
      expect { result }.not_to change { application.reload.attributes }
      expect(result).to be_error
      expect(result.message).to start_with('Client ID Metadata Document is not valid: ')
    end
  end

  context 'when another request is already fetching the document' do
    before do
      Rails.cache.write(described_class.cache_key(application), true)
    end

    it 'uses the stored metadata without fetching', :aggregate_failures do
      expect(result).to be_success
      expect(document_request).not_to have_been_requested
    end
  end

  context 'when another request claims the fetch first' do
    before do
      allow(Rails.cache).to receive(:write).and_call_original
      allow(Rails.cache).to receive(:write)
        .with(described_class.cache_key(application), true, hash_including(unless_exist: true))
        .and_return(false)
    end

    it 'uses the stored metadata without fetching', :aggregate_failures do
      expect(result).to be_success
      expect(document_request).not_to have_been_requested
    end
  end

  context 'when the user has hit the CIMD registration limit' do
    before do
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_call_original
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, user, :oauth_client_id_metadata_document_registration, scope: { user: user })
        .and_return(true)
    end

    it 'keeps the stored metadata without fetching', :aggregate_failures do
      expect { result }.not_to change { application.reload.attributes }
      expect(result).to be_success
      expect(document_request).not_to have_been_requested
    end

    it 'leaves the fetch to the next request that is not throttled' do
      result

      described_class.new(application, current_user: create(:user), request: request).execute

      expect(document_request).to have_been_requested.once
    end

    context 'when the document last confirmed the application more than 7 days ago' do
      before do
        application.update_column(:updated_at, 7.days.ago - 1.second)
      end

      it 'refuses the request without fetching', :aggregate_failures do
        expect { result }.not_to change { application.reload.attributes }
        expect(result).to be_error
        expect(result.reason).to eq(:rate_limited)
        expect(result.payload[:retry_after]).to be_positive
        expect(document_request).not_to have_been_requested
      end

      it 'does not reject the client for the next request that is not throttled', :aggregate_failures do
        result

        other = described_class.new(application, current_user: create(:user), request: request).execute

        expect(other).to be_success
        expect(document_request).to have_been_requested.once
      end
    end
  end

  describe '.record_fetch' do
    it 'marks a newly created application as fetched' do
      described_class.record_fetch(application, nil)

      result

      expect(document_request).not_to have_been_requested
    end
  end
end
