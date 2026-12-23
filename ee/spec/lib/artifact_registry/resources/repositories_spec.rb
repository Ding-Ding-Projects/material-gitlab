# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::Resources::Repositories, :aggregate_failures, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  include_context 'with an Artifact Registry resource'

  let(:repositories_url) { "#{base_url}/api/v1/#{slug}/repositories" }

  let(:repository_response) do
    {
      'id' => 'a1b2c3d4-0000-0000-0000-000000000000',
      'name' => name,
      'format' => 'maven',
      'kind' => 'hosted',
      'visibility' => 'private',
      'description' => 'A hosted Maven repository',
      'artifacts_count' => 12,
      'downloads_count' => 340,
      'size_bytes' => 987_654,
      'created_at' => '2026-07-01T10:00:00Z',
      'last_updated_at' => '2026-07-02T11:30:00Z',
      'created_by' => '101',
      'updated_by' => '202'
    }
  end

  describe '#repository' do
    subject(:result) { client.repository(slug: slug, name: name) }

    let(:perform) { result }
    let(:http_method) { :get }
    let(:request_url) { repository_url }

    context 'when AR returns 200 with a repository body' do
      it 'issues a GET to the repository detail path and returns a Repository', :aggregate_failures do
        request = stub_ar_get(status: 200, body: repository_response.to_json)

        expect(result).to be_a(ArtifactRegistry::Repository)
        expect(result.name).to eq(name)
        expect(request).to have_been_requested
      end

      it 'attaches the credential, User-Agent, and correlation id to the request', :aggregate_failures do
        correlation_id = 'correlation-abc-123'
        request = stub_request(:get, repository_url)
          .with(headers: {
            'Authorization' => "Bearer #{token}",
            'User-Agent' => "GitLab/#{Gitlab::VERSION}",
            'X-Request-Id' => correlation_id
          })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        Labkit::Correlation::CorrelationId.use_id(correlation_id) do
          expect(result).to be_a(ArtifactRegistry::Repository)
        end

        expect(request).to have_been_requested
      end

      it 'omits the correlation id header when there is no current correlation id' do
        allow(Labkit::Correlation::CorrelationId).to receive(:current_id).and_return(nil)
        stub_ar_get(status: 200, body: repository_response.to_json)

        result

        expect(a_request(:get, repository_url).with { |req| !req.headers.key?('X-Request-Id') })
          .to have_been_made
      end

      it 'acquires the credential through the token exchange with the current user and slug' do
        stub_ar_get(status: 200, body: repository_response.to_json)

        result

        expect(token_exchange).to have_received(:token_for).with(current_user, nil)
      end

      it 'sends no include_permissions and exposes nil permissions by default, whatever the body carries',
        :aggregate_failures do
        stub_ar_get(status: 200, body: repository_response.merge('permissions' => repository_permissions).to_json)

        expect(result.permissions).to be_nil
        expect(a_request(:get, repository_url).with { |req| req.uri.query.blank? }).to have_been_made
      end
    end

    context 'with include_permissions: true' do
      subject(:result) { client.repository(slug: slug, name: name, include_permissions: true) }

      def stub_ar_get_with_permissions(body)
        stub_request(:get, repository_url)
          .with(query: { include_permissions: 'true' })
          .to_return(status: 200, body: body.to_json, headers: json_headers)
      end

      it 'sends include_permissions=true and exposes the repository verdicts, stamped with the read and slug',
        :aggregate_failures do
        request = stub_ar_get_with_permissions(repository_response.merge('permissions' => repository_permissions))

        permissions = result.permissions

        expect(request).to have_been_requested
        expect(permissions).to be_a(ArtifactRegistry::Permissions::Verdicts)
        expect(permissions).to be_complete
        expect(permissions.allowed?('update_repository')).to be(true)
        expect(permissions.allowed?('delete_repository')).to be(false)
        expect(permissions.read).to eq(:repository)
        expect(permissions.slug).to eq(slug)
      end

      it 'drops an action the repository set does not name and reports a missing one as incomplete',
        :aggregate_failures do
        served = repository_permissions.except('delete_artifact').merge('publish_repository' => true)
        stub_ar_get_with_permissions(repository_response.merge('permissions' => served))

        permissions = result.permissions

        expect(permissions).not_to be_complete
        expect(permissions.missing_actions).to eq(%w[delete_artifact])
        expect(permissions.allowed?('publish_repository')).to be(false)
      end

      it 'exposes an absent verdict carrying the read and slug when the body has no permissions object',
        :aggregate_failures do
        stub_ar_get_with_permissions(repository_response)

        permissions = result.permissions

        expect(permissions).to be_absent
        expect(permissions.read).to eq(:repository)
        expect(permissions.slug).to eq(slug)
        expect(result.name).to eq(name)
      end

      it 'treats a permissions value that is not an object as absent' do
        stub_ar_get_with_permissions(repository_response.merge('permissions' => [true]))

        expect(result.permissions).to be_absent
      end
    end

    context 'when AR returns 404' do
      it 'returns nil' do
        stub_ar_get(status: 404, body: error_envelope(code: 'not_found').to_json)

        expect(result).to be_nil
      end

      it 'returns nil even when the 404 body is empty' do
        stub_ar_get(status: 404, body: '')

        expect(result).to be_nil
      end

      it 'returns nil even when the 404 body is malformed' do
        stub_ar_get(status: 404, body: 'bleh')

        expect(result).to be_nil
      end
    end

    context 'when AR answers 404 for a repository that does not exist' do
      before do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_get(status: 404, body: error_envelope(code: 'not_found').to_json)
      end

      it 'returns nil and reports nothing to error tracking', :aggregate_failures do
        expect(result).to be_nil
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end
    end

    context 'when AR returns 204 on a body-expecting call' do
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
    end

    context 'when slug or name is blank' do
      where(:slug, :name) do
        ''         | 'my-repo'
        'my-group' | ''
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_ar_get(status: 200, body: repository_response.to_json)

          expect { result }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when the slug and name contain path separators' do
      let(:slug) { 'grp/x' }
      let(:name) { 'evil/segment' }

      it 'percent-encodes each path segment so a value cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:get, "#{base_url}/api/v1/grp%2Fx/repositories/evil%2Fsegment")
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)
        traversed = stub_request(:get, "#{base_url}/api/v1/grp/x/repositories/evil/segment")

        result

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when a segment contains dot-segment traversal sequences' do
      let(:slug) { 'my-group' }
      let(:name) { '../../secret' }

      it 'escapes the separators so the value stays a single path segment', :aggregate_failures do
        encoded = stub_request(:get, "#{base_url}/api/v1/my-group/repositories/..%2F..%2Fsecret")
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)
        traversed = stub_request(:get, "#{base_url}/api/v1/secret")

        result

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when a whole path segment is a bare dot-segment' do
      where(:slug, :name) do
        '..'       | 'my-repo'
        'my-group' | '..'
      end

      with_them do
        it 'rejects the segment without contacting the token exchange or AR', :aggregate_failures do
          request = stub_ar_get(status: 200, body: repository_response.to_json)

          expect { result }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when a success response body is absent or unparseable' do
      it 'raises UnavailableError for an empty 200 body' do
        stub_ar_get(status: 200, body: '')

        expect { result }.to raise_error(described_class::UnavailableError)
      end

      it 'raises UnavailableError for an unparseable 200 body' do
        stub_request(:get, repository_url)
          .to_return(status: 200, body: 'this-is-not-json', headers: json_headers)

        expect { result }.to raise_error(described_class::UnavailableError)
      end

      it 'raises UnavailableError for a non-object JSON 200 body' do
        stub_request(:get, repository_url)
          .to_return(status: 200, body: [].to_json, headers: json_headers)

        expect { result }.to raise_error(described_class::UnavailableError)
      end

      it 'raises UnavailableError for valid JSON sent with a non-JSON content-type' do
        stub_request(:get, repository_url)
          .to_return(status: 200, body: repository_response.to_json, headers: { 'Content-Type' => 'text/plain' })

        expect { result }.to raise_error(described_class::UnavailableError)
      end

      it 'logs the malformed response so it is distinguishable from a transport outage' do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_get(status: 200, body: '')

        expect { result }.to raise_error(described_class::UnavailableError)
        expect(Gitlab::ErrorTracking).to have_received(:log_exception)
      end
    end

    context 'when AR returns a mapped error status' do
      where(:status, :error_class) do
        401 | described_class::AuthorizationError
        403 | described_class::AuthorizationError
        429 | described_class::UnavailableError
        500 | described_class::UnavailableError
        502 | described_class::UnavailableError
        503 | described_class::UnavailableError
        400 | described_class::ApiError
        409 | described_class::ApiError
        422 | described_class::ApiError
      end

      with_them do
        it 'raises the mapped exception and preserves the envelope request_id and status', :aggregate_failures do
          stub_ar_get(status: status, body: error_envelope(request_id: 'req-mapped-id').to_json)

          expect { result }.to raise_error(error_class) do |error|
            expect(error.request_id).to eq('req-mapped-id')
            expect(error.status).to eq(status)
          end
        end
      end
    end

    context 'when AR rejects the credential with 401 or 403' do
      where(:status) { [401, 403] }

      with_them do
        it 'reports one redacted entry and raises AuthorizationError with its status and request_id',
          :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          echoed = "rejected: Authorization: Bearer #{jwt_credential}"
          stub_ar_get(status: status, body: error_envelope(message: echoed, request_id: 'req-auth-id').to_json)

          expect { result }.to raise_error(described_class::AuthorizationError) do |error|
            expect(error.status).to eq(status)
            expect(error.request_id).to eq('req-auth-id')
            expect(error.message).to include('Bearer [REDACTED]')
            expect(error.message).not_to include(jwt_credential[0, 40])
          end

          expect(Gitlab::ErrorTracking).to have_received(:log_exception).once
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
            instance_of(described_class::AuthorizationError),
            hash_including(url: base_url, method: :get, status: status, request_id: 'req-auth-id', slug: slug)
          )
          expect(Gitlab::ErrorTracking).to have_received(:log_exception) do |logged, _context|
            expect(logged.message).not_to include(jwt_credential[0, 40])
          end
        end
      end
    end

    context 'when a mapped error response has no usable error envelope' do
      it 'raises the mapped error with a nil request_id when the body has no error object', :aggregate_failures do
        stub_ar_get(status: 401, body: { detail: 'nope' }.to_json)

        expect { result }.to raise_error(described_class::AuthorizationError) do |error|
          expect(error.request_id).to be_nil
        end
      end

      it 'raises the mapped error when the error body is empty', :aggregate_failures do
        stub_ar_get(status: 422, body: '')

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(422)
        end
      end

      it 'omits an error object whose keys all fall outside the snippet allowlist', :aggregate_failures do
        stub_ar_get(status: 422, body: { errors: { name: ['taken'] } }.to_json)

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(422)
          expect(error.code).to be_nil
          # A nil message renders as the exception class name, so the body contributed nothing.
          expect(error.message).to eq(described_class::ApiError.name)
        end
      end

      context 'when an unrecognized JSON error object carries an allowlisted key' do
        where(:allowlisted_key) { %w[detail message title] }

        with_them do
          it 'snippets that value into the message' do
            stub_ar_get(status: 403, body: { allowlisted_key => 'the request was rejected' }.to_json)

            expect { result }.to raise_error(described_class::AuthorizationError, 'the request was rejected')
          end
        end
      end

      it 'omits a non-String value under an allowlisted key, so a nested credential cannot reach the message' do
        body = { detail: { upstream_api_key: 'sk_live_0123456789abcdef' } } # gitleaks:allow
        stub_ar_get(status: 401, body: body.to_json)

        expect { result }.to raise_error(described_class::AuthorizationError) do |error|
          expect(error.message).to be_blank
        end
      end

      it 'redacts a credential carried in an unrecognized JSON error object', :aggregate_failures do
        stub_ar_get(status: 401, body: { detail: "rejected Bearer #{jwt_credential}" }.to_json)

        expect { result }.to raise_error(described_class::AuthorizationError) do |error|
          expect(error.message).not_to include(jwt_credential)
          expect(error.message).to include('Bearer [REDACTED]')
        end
      end

      it 'caps an unrecognized JSON error object at the snippet limit' do
        stub_ar_get(status: 401, body: { detail: 'x' * 500 }.to_json)

        expect { result }.to raise_error(described_class::AuthorizationError) do |error|
          expect(error.message.length).to eq(ArtifactRegistry::Redaction::MAX_SNIPPET)
        end
      end

      it 'snippets a non-JSON error body into the message and caps it at the snippet limit',
        :aggregate_failures do
        html_body = "<html><body>#{'x' * 500}</body></html>"
        stub_request(:get, repository_url)
          .to_return(status: 500, body: html_body, headers: { 'Content-Type' => 'text/html' })

        expect { result }.to raise_error(described_class::UnavailableError) do |error|
          expect(error.message.length).to eq(ArtifactRegistry::Redaction::MAX_SNIPPET)
          expect(error.message).to start_with('<html>')
        end
      end

      it 'redacts an echoed Authorization header from the snippet', :aggregate_failures do
        echoed_body = "Request rejected: Authorization: Bearer #{jwt_credential} (invalid)"
        stub_request(:get, repository_url)
          .to_return(status: 400, body: echoed_body, headers: { 'Content-Type' => 'text/plain' })

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.message).not_to include(jwt_credential)
          expect(error.message).to include('Bearer [REDACTED]')
          expect(error.message).to start_with('Request rejected:')
        end
      end

      it 'redacts a bare JWT-shaped string from the snippet', :aggregate_failures do
        stub_request(:get, repository_url)
          .to_return(status: 400, body: "token #{jwt_credential} was rejected",
            headers: { 'Content-Type' => 'text/plain' })

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.message).not_to include(jwt_credential)
          expect(error.message).to eq('token [REDACTED] was rejected')
        end
      end

      it 'redacts before truncating, so a long body cannot leak a credential prefix' do
        stub_request(:get, repository_url)
          .to_return(status: 400, body: "Bearer #{jwt_credential} #{'x' * 500}",
            headers: { 'Content-Type' => 'text/plain' })

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.message).not_to include(jwt_credential[0, 40])
        end
      end
    end

    context 'when an error status carries an unreadable JSON body' do
      context 'when the unreadable body answers a 401 or 403' do
        where(:status) { [401, 403] }

        with_them do
          it 'reports the AuthorizationError exactly once and keeps the parse failure as its cause',
            :aggregate_failures do
            allow(Gitlab::ErrorTracking).to receive(:log_exception)
            stub_ar_get(status: status, body: 'not json')

            expect { result }.to raise_error(described_class::AuthorizationError) do |error|
              expect(error.cause).to be_a(Faraday::ParsingError)
            end
            expect_auth_failure_reported_once(status)
          end
        end
      end
    end

    context 'when AR returns a redirect' do
      it 'surfaces the 3xx as a typed error and never contacts the Location host', :aggregate_failures do
        redirect_target = 'https://elsewhere.example.test/steal'
        stub_request(:get, repository_url)
          .to_return(status: 302, headers: { 'Location' => redirect_target })
        target = stub_request(:get, redirect_target)

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(302)
        end
        expect(target).not_to have_been_requested
      end
    end

    context 'when a transport failure occurs on the GET' do
      before do
        stub_request(:get, repository_url).to_timeout
      end

      it 'retries the idempotent GET once and then raises UnavailableError', :aggregate_failures do
        stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)

        expect { result }.to raise_error(described_class::UnavailableError)
        expect(a_request(:get, repository_url)).to have_been_made.times(retry_options[:max] + 1)
      end

      it 'logs each transport exception without leaking the credential', :aggregate_failures do
        logged = []
        allow(Gitlab::ErrorTracking).to receive(:log_exception) { |*args| logged << args }
        stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)

        expect { result }.to raise_error(described_class::UnavailableError)
        # max + 1 sanitized per-attempt reports plus one terminal delivery attempt.
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).exactly(retry_options[:max] + 2).times
        expect(logged.to_s).not_to include(token)
      end
    end

    context 'when the GET fails with a TLS error' do
      before do
        stub_request(:get, repository_url).to_raise(Faraday::SSLError.new('certificate verify failed'))
      end

      it 'raises UnavailableError with a TLS-specific message and does not retry', :aggregate_failures do
        expect { result }.to raise_error(
          described_class::UnavailableError, /TLS connection failed.*certificate verify failed/
        )
        expect(a_request(:get, repository_url)).to have_been_made.once
      end
    end

    context 'when AR returns a 5xx status' do
      it 'raises UnavailableError without retrying', :aggregate_failures do
        request = stub_ar_get(status: 503, body: error_envelope(code: 'service_unavailable').to_json)

        expect { result }.to raise_error(described_class::UnavailableError)
        expect(request).to have_been_requested.once
      end
    end
  end

  describe '#repositories' do
    let(:perform) { client.repositories(slug: slug) }
    let(:http_method) { :get }
    let(:request_url) { repositories_url }
    let(:next_cursor) { 'eyJpZCI6MjB9' }
    let(:prev_cursor) { 'eyJpZCI6MTB9' }

    let(:other_repository_response) do
      repository_response.merge(
        'id' => 'b2c3d4e5-0000-0000-0000-000000000000',
        'name' => 'other-repo',
        'created_by' => '303',
        'updated_by' => '404'
      )
    end

    let(:repositories_body) do
      { 'repositories' => [repository_response, other_repository_response] }.to_json
    end

    let(:repositories_body_with_permissions) do
      {
        'permissions' => namespace_permissions,
        'repositories' => [
          repository_response.merge('permissions' => repository_permissions),
          other_repository_response.merge('permissions' => repository_permissions.merge('delete_repository' => true))
        ]
      }
    end

    context 'when AR returns a 200 with a page of repositories' do
      it 'parses the repositories into Repository value objects on the page', :aggregate_failures do
        request = stub_ar_list(body: repositories_body)
        page = client.repositories(slug: slug)

        expect(request).to have_been_requested
        expect(page.nodes).to all(be_a(ArtifactRegistry::Repository))
        expect(page.nodes.map(&:name)).to eq(%w[my-repo other-repo])
      end

      it 'returns an empty page when the repositories array is empty' do
        stub_ar_list(body: { 'repositories' => [] }.to_json)

        expect(client.repositories(slug: slug).nodes).to eq([])
      end

      it 'resolves a populated page from a single request with no per-element follow-up', :aggregate_failures do
        list = stub_ar_list(body: repositories_body)
        detail = stub_request(:get, "#{base_url}/api/v1/#{slug}/repositories/my-repo")

        client.repositories(slug: slug)

        expect(list).to have_been_requested.once
        expect(detail).not_to have_been_requested
      end

      it 'passes created_by and updated_by through as the raw opaque strings', :aggregate_failures do
        stub_ar_list(body: repositories_body)
        first = client.repositories(slug: slug).nodes.first

        expect(first.created_by).to eq('101')
        expect(first.updated_by).to eq('202')
      end

      it 'sends no include_permissions and exposes nil permissions by default, whatever the envelope carries',
        :aggregate_failures do
        stub_ar_list(body: repositories_body_with_permissions.to_json)

        page = client.repositories(slug: slug)

        expect(a_request(:get, repositories_url).with { |req| req.uri.query.blank? }).to have_been_made
        expect(page.permissions).to be_nil
        expect(page.nodes.map(&:permissions)).to all(be_nil)
      end
    end

    context 'with include_permissions: true' do
      def stub_ar_list_with_permissions(body, query: { include_permissions: 'true' })
        stub_request(:get, repositories_url)
          .with(query: query)
          .to_return(status: 200, body: body.to_json, headers: json_headers)
      end

      it 'sends include_permissions=true alongside the other query parameters' do
        request = stub_ar_list_with_permissions(repositories_body_with_permissions,
          query: { format: 'maven', limit: '50', include_permissions: 'true' })

        client.repositories(slug: slug, format: 'maven', limit: 50, include_permissions: true)

        expect(request).to have_been_requested
      end

      it 'exposes the envelope namespace verdicts on the page and each row its own repository verdicts',
        :aggregate_failures do
        stub_ar_list_with_permissions(repositories_body_with_permissions)

        page = client.repositories(slug: slug, include_permissions: true)

        expect(page.permissions).to be_a(ArtifactRegistry::Permissions::Verdicts)
        expect(page.permissions).to be_complete
        expect(page.permissions.allowed?('create_repository')).to be(true)
        expect(page.permissions.allowed?('read_artifact')).to be(false)
        expect(page.permissions.read).to eq(:repositories)
        expect(page.permissions.slug).to eq(slug)

        expect(page.nodes.map(&:name)).to eq(%w[my-repo other-repo])
        expect(page.nodes.first.visibility).to eq('private')
        expect(page.nodes.map { |row| row.permissions.allowed?('delete_repository') }).to eq([false, true])
        expect(page.nodes.map { |row| row.permissions.allowed?('create_repository') }).to all(be(false))
        expect(page.nodes.map { |row| row.permissions.read }).to all(eq(:repositories))
        expect(page.nodes.map { |row| row.permissions.slug }).to all(eq(slug))
      end

      it 'exposes absent verdicts carrying the read and slug when the envelope and its rows have none',
        :aggregate_failures do
        stub_ar_list_with_permissions({ 'repositories' => [repository_response] })

        page = client.repositories(slug: slug, include_permissions: true)

        expect(page.permissions).to be_absent
        expect(page.permissions.read).to eq(:repositories)
        expect(page.permissions.slug).to eq(slug)
        expect(page.nodes.first.permissions).to be_absent
        expect(page.nodes.first.permissions.read).to eq(:repositories)
        expect(page.nodes.first.name).to eq(name)
      end

      it 'exposes the envelope verdicts as incomplete when an action of the namespace set is missing' do
        served = namespace_permissions.except('create_repository')
        stub_ar_list_with_permissions(repositories_body_with_permissions.merge('permissions' => served))

        page = client.repositories(slug: slug, include_permissions: true)

        expect(page.permissions.missing_actions).to eq(%w[create_repository])
      end
    end

    context 'with query parameters' do
      it 'forwards format, kind, sort, order, limit, and cursor as query parameters' do
        request = stub_request(:get, repositories_url)
          .with(query: {
            format: 'maven', kind: 'hosted', sort: 'name', order: 'asc', limit: '50', cursor: 'opaque-cursor'
          })
          .to_return(status: 200, body: repositories_body, headers: json_headers)

        client.repositories(
          slug: slug, format: 'maven', kind: 'hosted', sort: 'name', order: 'asc', limit: 50, cursor: 'opaque-cursor'
        )

        expect(request).to have_been_requested
      end

      it 'omits the query parameters that were not supplied' do
        stub_ar_list(body: repositories_body)

        client.repositories(slug: slug)

        expect(a_request(:get, repositories_url).with { |req| req.uri.query.blank? }).to have_been_made
      end

      it 'sends a single-valued format and kind as one unbracketed parameter each' do
        request = stub_query_string('format=maven&kind=hosted&limit=50')

        client.repositories(slug: slug, format: 'maven', kind: 'hosted', limit: 50)

        expect(request).to have_been_requested
      end

      context 'with list-valued filters' do
        around do |example|
          notation = WebMock::Config.instance.query_values_notation
          WebMock::Config.instance.query_values_notation = :flat_array
          example.run
        ensure
          WebMock::Config.instance.query_values_notation = notation
        end

        it 'repeats format and kind once per value, rather than bracketing the key' do
          request = stub_query_string('format=docker&format=oci&kind=hosted&kind=remote&limit=50')

          client.repositories(slug: slug, format: %w[docker oci], kind: %w[hosted remote], limit: 50)

          expect(request).to have_been_requested
        end
      end

      def stub_query_string(query_string)
        stub_request(:get, "#{repositories_url}?#{query_string}")
          .to_return(status: 200, body: repositories_body, headers: json_headers)
      end

      it 'forwards a cursor verbatim on a follow-up call' do
        request = stub_request(:get, repositories_url)
          .with(query: { cursor: next_cursor })
          .to_return(status: 200, body: repositories_body, headers: json_headers)

        client.repositories(slug: slug, cursor: next_cursor)

        expect(request).to have_been_requested
      end
    end

    context 'when parsing the Link header for cursors (RFC 8288)' do
      def stub_list_with_link(link)
        stub_ar_list(body: repositories_body, headers: json_headers.merge('Link' => link))
      end

      it 'reads the next and prev cursors from the Link header', :aggregate_failures do
        next_url = "#{base_url}/api/v1/#{slug}/repositories?limit=20&cursor=#{next_cursor}"
        prev_url = "#{base_url}/api/v1/#{slug}/repositories?limit=20&cursor=#{prev_cursor}"
        stub_list_with_link(%(<#{next_url}>; rel="next", <#{prev_url}>; rel="prev"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to eq(next_cursor)
        expect(page.prev_cursor).to eq(prev_cursor)
      end

      it 'returns a nil prev cursor and logs nothing on the first page (Link carries only rel="next")',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_list_with_link(%(<#{base_url}/api/v1/#{slug}/repositories?cursor=#{next_cursor}>; rel="next"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to eq(next_cursor)
        expect(page.prev_cursor).to be_nil
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'returns a nil next cursor and logs nothing on the final page (Link carries only rel="prev")',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_list_with_link(%(<#{base_url}/api/v1/#{slug}/repositories?cursor=#{prev_cursor}>; rel="prev"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(page.prev_cursor).to eq(prev_cursor)
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'returns nil cursors and logs nothing when the response carries no Link header', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_list(body: repositories_body)

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(page.prev_cursor).to be_nil
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'returns nil cursors and logs when a link URI is malformed', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_list_with_link('<https://ar/a b?cursor=x>; rel="next"')

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(page.prev_cursor).to be_nil
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
          instance_of(URI::InvalidURIError), hash_including(url: base_url, slug: slug)
        )
      end

      it 'keeps the prev cursor when another link URI is malformed', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        prev_url = "#{repositories_url}?limit=20&cursor=#{prev_cursor}"
        stub_list_with_link(%(<https://ar/a b?cursor=x>; rel="next", <#{prev_url}>; rel="prev"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(page.prev_cursor).to eq(prev_cursor)
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
          instance_of(URI::InvalidURIError), hash_including(url: base_url, slug: slug)
        )
      end

      it 'returns a nil next cursor and logs when the next link carries no cursor', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_list_with_link(%(<#{repositories_url}?limit=20>; rel="next"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
          instance_of(described_class::Error), hash_including(url: base_url, slug: slug)
        )
      end

      context 'when the parser drops every rel the client reads' do
        shared_examples 'a Link header the parser yields no usable rel from' do
          it 'returns nil cursors and logs the dropped header', :aggregate_failures do
            allow(Gitlab::ErrorTracking).to receive(:log_exception)
            stub_list_with_link(link)

            page = client.repositories(slug: slug)

            expect(page.next_cursor).to be_nil
            expect(page.prev_cursor).to be_nil
            expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
              instance_of(described_class::Error), hash_including(url: base_url, slug: slug)
            )
          end
        end

        context 'when the only rel is the "previous" synonym of "prev"' do
          let(:link) { %(<#{repositories_url}?cursor=#{prev_cursor}>; rel="previous") }

          it_behaves_like 'a Link header the parser yields no usable rel from'
        end

        context 'when an unclosed quoted value hides the only next relation' do
          let(:link) { %(<#{repositories_url}?cursor=C1>; title="5; rel="next") }

          it_behaves_like 'a Link header the parser yields no usable rel from'
        end
      end

      it 'reads the next cursor from a link URI that contains a comma and logs nothing', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_list_with_link(%(<#{repositories_url}?cursor=a,b>; rel="next"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to eq('a,b')
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'reads the next cursor from a link URI longer than 500 characters and logs nothing', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        long_cursor = 'x' * 520
        stub_list_with_link(%(<#{repositories_url}?cursor=#{long_cursor}>; rel="next"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to eq(long_cursor)
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'reads the relation only from the rel parameter, not from another parameter that ends in rel',
        :aggregate_failures do
        stub_list_with_link(%(<#{repositories_url}?cursor=#{prev_cursor}>; myrel="next"; rel="prev"))

        page = client.repositories(slug: slug)

        expect(page.next_cursor).to be_nil
        expect(page.prev_cursor).to eq(prev_cursor)
      end
    end

    # A non-Hash body is refused on body_class alone and reports no list_class.
    # The rest share body_class: Hash, so list_class is what tells them apart
    # in Sentry.
    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body',
        status: 204, body: '', body_class: 'NilClass', expect_no_list_class: true
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{}', body_class: 'Hash', list_class: 'NilClass', label: 'no repositories key'

      # Only the envelope reads. A bare array is refused on the body's own class,
      # before anything looks inside it, so a page of well-formed repository
      # objects is refused exactly as a page of strings is.
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '[{"name":"my-repo"}]', body_class: 'Array', expect_no_list_class: true,
        label: 'bare array of repository objects'
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '["oops"]', body_class: 'Array', expect_no_list_class: true,
        label: 'bare array of strings'

      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{"repositories":null}', body_class: 'Hash', list_class: 'NilClass',
        label: 'null repositories'
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{"repositories":{}}', body_class: 'Hash', list_class: 'Hash',
        label: 'object repositories'
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{"repositories":"oops"}', body_class: 'Hash', list_class: 'String',
        label: 'non-array repositories'
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{"repositories":["oops"]}', body_class: 'Hash', list_class: 'Array',
        label: 'array of strings'

      # Every element is checked, not just the first. Relaxing the guard to `list.first.is_a?(Hash)` or
      # `list.grep(Hash)` keeps the cases above green while a part-malformed page either drops rows or raises inside
      # Repository.new.
      it_behaves_like 'rejecting an unexpected success body',
        status: 200, body: '{"repositories":[{"name":"my-repo"},"oops"]}', body_class: 'Hash',
        list_class: 'Array', label: 'array mixing objects and strings'
    end

    context 'when slug is blank or a bare dot-segment' do
      where(:slug) { ['', '..'] }

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_ar_list(body: repositories_body)

          expect { client.repositories(slug: slug) }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when AR returns 404 (the slug did not resolve to a namespace)' do
      before do
        stub_request(:get, repositories_url)
          .to_return(
            status: 404,
            body: error_envelope(code: 'not_found', message: 'namespace not found', request_id: 'req-404').to_json,
            headers: json_headers
          )
      end

      # AR answers 404 both for a namespace that does not exist and for one the caller may not
      # see, so the absence is reported the way #repository reports it rather than raised.
      it 'returns nil rather than raising' do
        expect(client.repositories(slug: slug)).to be_nil
      end

      it 'logs the envelope, so a slug that drifted from AR is still diagnosable' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(an_instance_of(described_class::ApiError),
            hash_including(url: base_url, slug: slug)) do |error, _context|
          expect(error.status).to eq(404)
          expect(error.code).to eq('not_found')
          expect(error.request_id).to eq('req-404')
        end

        client.repositories(slug: slug)
      end

      it 'returns nil even when the 404 body is empty' do
        stub_request(:get, repositories_url).to_return(status: 404, body: '')

        expect(client.repositories(slug: slug)).to be_nil
      end
    end

    context 'when AR answers 403 with a namespace state reason code' do
      it 'raises NamespaceStateError carrying the code and files no error report', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_request(:get, repositories_url).to_return(
          status: 403,
          body: error_envelope(code: 'namespace_disabled', message: 'disabled', request_id: 'req-403').to_json,
          headers: json_headers
        )

        expect { client.repositories(slug: slug) }
          .to raise_error(described_class::NamespaceStateError, 'disabled') do |error|
            expect(error).to have_attributes(status: 403, code: 'namespace_disabled', request_id: 'req-403')
          end
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end
    end

    context 'when the slug contains path separators' do
      let(:slug) { 'grp/x' }

      it 'percent-encodes the slug segment so it cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:get, "#{base_url}/api/v1/grp%2Fx/repositories")
          .to_return(status: 200, body: repositories_body, headers: json_headers)
        traversed = stub_request(:get, "#{base_url}/api/v1/grp/x/repositories")

        client.repositories(slug: slug)

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end
  end

  describe '#repository_statistics' do
    let(:format) { 'maven' }
    let(:http_method) { :get }
    let(:request_url) { "#{repository_url}/statistics" }

    let(:stored_counters) { { 'artifacts_count' => 3, 'size_bytes' => 987_654, 'downloads_count' => 11 } }
    let(:maven_statistics) do
      stored_counters.merge('packages_count' => 1, 'versions_count' => 2, 'files_count' => 6)
    end

    let(:npm_statistics) do
      stored_counters.merge('packages_count' => 4, 'versions_count' => 8, 'files_count' => 10,
        'dist_tags_count' => 12)
    end

    let(:container_statistics) do
      stored_counters.merge('images_count' => 5, 'tags_count' => 7, 'manifests_count' => 9)
    end

    let(:statistics_response) { maven_statistics }

    def perform
      client.repository_statistics(slug: slug, repository_name: name, format: format)
    end

    it 'reads the repository statistics path with no query and no format segment', :aggregate_failures do
      request = stub_request(:get, request_url)
        .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)

      perform

      expect(request).to have_been_requested.once
      expect(a_request(:get, request_url).with { |req| req.uri.query.blank? }).to have_been_made
      expect(a_request(:get, %r{/#{format}/})).not_to have_been_made
    end

    context 'with each format branch of the response' do
      where(:format, :branch, :reader, :count, :other_reader) do
        'maven'  | :maven_statistics     | :packages_count | 1 | :images_count
        'npm'    | :npm_statistics       | :packages_count | 4 | :images_count
        'docker' | :container_statistics | :images_count   | 5 | :packages_count
        'oci'    | :container_statistics | :images_count   | 5 | :packages_count
      end

      with_them do
        it 'returns a RepositoryStatistics with the family count and nil for the other', :aggregate_failures do
          stub_request(:get, request_url)
            .to_return(status: 200, body: public_send(branch).to_json, headers: json_headers)

          result = perform

          expect(result).to be_a(ArtifactRegistry::RepositoryStatistics)
          expect(result.public_send(reader)).to eq(count)
          expect(result.public_send(other_reader)).to be_nil
        end
      end
    end

    context 'when the hosted repository holds nothing' do
      where(:format, :branch, :reader) do
        'maven'  | :maven_statistics     | :packages_count
        'docker' | :container_statistics | :images_count
      end

      with_them do
        it 'reads the zero count as a count rather than an absence' do
          body = public_send(branch).merge(reader.to_s => 0)
          stub_request(:get, request_url).to_return(status: 200, body: body.to_json, headers: json_headers)

          expect(perform.public_send(reader)).to eq(0)
        end
      end
    end

    context 'when AR answers 404' do
      where(:body) do
        [
          '{"error":{"code":"not_found"}}',
          '',
          'not json'
        ]
      end

      with_them do
        it 'returns nil and reports nothing to error tracking', :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(status: 404, body: body, headers: json_headers)

          expect(perform).to be_nil
          expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
        end
      end
    end

    context 'when AR answers 401, 403, or a 4xx other than 404' do
      where(:status, :error_class, :log_count) do
        401 | described_class::AuthorizationError | 1
        403 | described_class::AuthorizationError | 1
        400 | described_class::ApiError           | 0
        409 | described_class::ApiError           | 0
        422 | described_class::ApiError           | 0
      end

      with_them do
        it 'raises the mapped exception preserving request_id and status, reporting only a 401 or 403',
          :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(
            status: status, body: error_envelope(request_id: 'req-stats-id').to_json, headers: json_headers
          )

          expect { perform }.to raise_error(error_class) do |error|
            expect(error.status).to eq(status)
            expect(error.request_id).to eq('req-stats-id')
          end
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).exactly(log_count).times
          expect(Gitlab::ErrorTracking).to have_received(:log_exception)
            .with(instance_of(error_class), hash_including(status: status, request_id: 'req-stats-id'))
            .exactly(log_count).times
        end
      end
    end

    context 'when AR answers 429 or a 5xx' do
      where(:status) { [429, 500, 501, 502, 503] }

      with_them do
        it 'raises UnavailableError preserving request_id and status, with one error-tracking delivery carrying both',
          :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(
            status: status, body: error_envelope(request_id: 'req-stats-id').to_json, headers: json_headers
          )

          expect { perform }.to raise_error(described_class::UnavailableError) do |error|
            expect(error.status).to eq(status)
            expect(error.request_id).to eq('req-stats-id')
          end
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).once.with(
            instance_of(described_class::UnavailableError),
            hash_including(status: status, request_id: 'req-stats-id')
          )
        end
      end
    end

    context 'when AR answers a 500 whose body fails JSON parsing' do
      it 'raises UnavailableError keeping the status, with one error-tracking delivery carrying it',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_request(:get, request_url).to_return(status: 500, body: 'not json', headers: json_headers)

        expect { perform }.to raise_error(described_class::UnavailableError, /unreadable response/) do |error|
          expect(error.status).to eq(500)
        end
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).once.with(
          instance_of(described_class::UnavailableError), hash_including(status: 500)
        )
      end
    end

    context 'when a timeout or connection failure occurs on the GET' do
      let(:timeout) { ->(stub) { stub.to_timeout } }
      let(:connection_failure) { ->(stub) { stub.to_raise(Faraday::ConnectionFailed) } }

      where(:failure, :fail_request) do
        'a timeout'            | ref(:timeout)
        'a connection failure' | ref(:connection_failure)
      end

      with_them do
        it 'retries once, raises UnavailableError, and logs each attempt plus the terminal failure',
          :aggregate_failures do
          logged = []
          allow(Gitlab::ErrorTracking).to receive(:log_exception) { |*args| logged << args }
          stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)
          fail_request.call(stub_request(:get, request_url))

          expect { perform }.to raise_error(described_class::UnavailableError)
          expect(a_request(:get, request_url)).to have_been_made.times(retry_options[:max] + 1)
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).exactly(retry_options[:max] + 2).times
          expect(logged.to_s).not_to include(token)
        end
      end
    end

    context 'when the GET fails with a TLS error' do
      it 'raises UnavailableError without retrying, logging the one attempt plus the terminal failure',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_request(:get, request_url).to_raise(Faraday::SSLError.new('certificate verify failed'))

        expect { perform }.to raise_error(
          described_class::UnavailableError, /TLS connection failed.*certificate verify failed/
        )
        expect(a_request(:get, request_url)).to have_been_made.once
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).twice
      end
    end

    context 'when handling the credential' do
      let(:service_credential) { instance_double(ArtifactRegistry::ServiceCredential, token: 'svc') }

      it 'sends the per-user token as a Bearer header and no service-token header, never in the URI',
        :aggregate_failures do
        stub_request(:get, request_url)
          .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)

        perform

        expect(token_exchange).to have_received(:token_for).with(current_user, nil)
        expect(a_request(:get, request_url).with(headers: { 'Authorization' => "Bearer #{token}" }))
          .to have_been_made
        expect(
          a_request(:get, request_url)
            .with { |req| req.headers.key?(ArtifactRegistry::Transport::SERVICE_TOKEN_HEADER) }
        ).not_to have_been_made
        expect(a_request(:get, request_url).with { |req| req.uri.to_s.exclude?(token) }).to have_been_made
        expect(service_credential).not_to have_received(:token)
      end
    end

    context 'when AR answers 200 without the count the format family requires' do
      context 'with a maven read' do
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{}',
          body_class: 'Hash', label: 'maven, no count'
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"images_count":5}',
          body_class: 'Hash', label: 'maven, only images_count'
      end

      context 'with an npm read' do
        let(:format) { 'npm' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"images_count":5}',
          body_class: 'Hash', label: 'npm, only images_count'
      end

      context 'with a docker read' do
        let(:format) { 'docker' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{}',
          body_class: 'Hash', label: 'docker, no count'
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"packages_count":1}',
          body_class: 'Hash', label: 'docker, only packages_count'
      end

      context 'with an oci read' do
        let(:format) { 'oci' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"packages_count":1}',
          body_class: 'Hash', label: 'oci, only packages_count'
      end
    end

    context 'when AR answers 200 with the family count present but null' do
      where(:format, :body, :reader) do
        'maven'  | '{"packages_count":null}' | :packages_count
        'npm'    | '{"packages_count":null}' | :packages_count
        'docker' | '{"images_count":null}'   | :images_count
        'oci'    | '{"images_count":null}'   | :images_count
      end

      with_them do
        it 'returns the value object with a null count rather than refusing the body', :aggregate_failures do
          stub_request(:get, request_url).to_return(status: 200, body: body, headers: json_headers)

          result = perform

          expect(result).to be_a(ArtifactRegistry::RepositoryStatistics)
          expect(result.public_send(reader)).to be_nil
        end
      end
    end

    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body', status: 200, body: '["oops"]', body_class: 'Array'
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
    end

    context 'when slug or the repository name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | ''
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_request(:get, %r{#{Regexp.escape(base_url)}}).to_return(
            status: 200, body: statistics_response.to_json, headers: json_headers
          )

          expect { perform }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when the format is not one Artifact Registry serves' do
      where(:format) { [nil, '', 'helm', 'not-a-format'] }

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_request(:get, %r{#{Regexp.escape(base_url)}}).to_return(
            status: 200, body: statistics_response.to_json, headers: json_headers
          )

          expect { perform }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when the slug and repository name contain path separators' do
      let(:slug) { 'grp/x' }
      let(:name) { 'evil/segment' }

      it 'percent-encodes each path segment so a value cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:get, "#{base_url}/api/v1/grp%2Fx/repositories/evil%2Fsegment/statistics")
          .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)
        traversed = stub_request(:get, "#{base_url}/api/v1/grp/x/repositories/evil/segment/statistics")

        perform

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end
  end

  describe '#create_repository' do
    let(:perform) { client.create_repository(slug: slug, name: name, format: 'maven') }
    let(:http_method) { :post }
    let(:request_url) { repositories_url }

    context 'when AR returns 201 with the created repository' do
      it 'POSTs the full body, attaches the Bearer credential, and returns the created Repository',
        :aggregate_failures do
        request = stub_request(:post, repositories_url)
          .with(
            body: {
              name: name,
              format: 'maven',
              kind: 'hosted',
              visibility: 'private',
              description: 'A hosted Maven repository'
            },
            headers: { 'Authorization' => "Bearer #{token}" }
          )
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        result = client.create_repository(
          slug: slug,
          name: name,
          format: 'maven',
          kind: 'hosted',
          visibility: 'private',
          description: 'A hosted Maven repository'
        )

        expect(result).to be_a(ArtifactRegistry::Repository)
        expect(result.name).to eq(name)
        expect(request).to have_been_requested
      end

      it 'omits the optional fields the caller did not provide' do
        request = stub_request(:post, repositories_url)
          .with(body: { name: name, format: 'maven' })
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven')

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies remote settings' do
      let(:settings) do
        { url: 'https://upstream.example.test', cache_validity_hours: 24,
          credentials: { username: 'upstream-user', password: 'upstream-secret' } }
      end

      it 'sends the settings object through without interpreting it' do
        request = stub_request(:post, repositories_url)
          .with(body: { name: name, format: 'maven', kind: 'remote', settings: settings })
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'remote', settings: settings)

        expect(request).to have_been_requested
      end

      it 'keeps the settings object when the other optional fields are absent, rather than compacting it away' do
        request = stub_request(:post, repositories_url)
          .with(body: { name: name, format: 'maven', kind: 'remote',
                        settings: { url: 'https://upstream.example.test' } })
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'remote',
          settings: { url: 'https://upstream.example.test' })

        expect(request).to have_been_requested
      end

      it 'does not reach inside the settings object, so a nil nested in it survives as JSON null' do
        request = stub_request(:post, repositories_url)
          .with(body: '{"name":"my-repo","format":"maven","kind":"remote","settings":' \
                  '{"url":"https://upstream.example.test","credentials":null}}')
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'remote',
          settings: { url: 'https://upstream.example.test', credentials: nil })

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies an upstream list' do
      let(:upstream_repository_ids) do
        %w[
          01928f3a-7b2c-7d4e-8f5a-000000000003
          01928f3a-7b2c-7d4e-8f5a-000000000001
          01928f3a-7b2c-7d4e-8f5a-000000000002
        ]
      end

      let(:create_virtual) do
        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'virtual',
          upstream_repository_ids: upstream_repository_ids)
      end

      it 'sends the ids on a virtual create in the order given' do
        request = stub_request(:post, repositories_url)
          .with(body: '{"name":"my-repo","format":"maven","kind":"virtual","upstream_repository_ids":' \
                  '["01928f3a-7b2c-7d4e-8f5a-000000000003","01928f3a-7b2c-7d4e-8f5a-000000000001",' \
                  '"01928f3a-7b2c-7d4e-8f5a-000000000002"]}')
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        create_virtual

        expect(request).to have_been_requested
      end

      it 'sends an empty list as an empty array rather than omitting it' do
        request = stub_request(:post, repositories_url)
          .with(body: '{"name":"my-repo","format":"maven","kind":"virtual","upstream_repository_ids":[]}')
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'virtual',
          upstream_repository_ids: [])

        expect(request).to have_been_requested
      end

      it 'omits the key on a virtual create that carries no list' do
        request = stub_request(:post, repositories_url)
          .with(body: '{"name":"my-repo","format":"maven","kind":"virtual"}')
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven', kind: 'virtual')

        expect(request).to have_been_requested
      end

      where(:kind, :settings) do
        nil      | nil
        'hosted' | nil
        'remote' | { url: 'https://upstream.example.test' }
      end

      with_them do
        let(:create_non_virtual) do
          client.create_repository(slug: slug, name: name, format: 'maven', kind: kind, settings: settings,
            upstream_repository_ids: upstream_repository_ids)
        end

        it 'refuses the list on a non-virtual create without contacting AR', :aggregate_failures do
          request = stub_request(:post, repositories_url)

          expect { create_non_virtual }
            .to raise_error(ArgumentError, 'upstream_repository_ids is only accepted for a virtual repository')
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end

      it 'raises ApiError carrying the upstream id AR refused', :aggregate_failures do
        stub_request(:post, repositories_url).to_return(
          status: 422,
          body: error_envelope(code: 'unprocessable_entity', message: 'upstream repository is not eligible')
            .deep_merge(error: { details: { upstream_repository_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' } })
            .to_json,
          headers: json_headers
        )

        expect { create_virtual }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(422)
          expect(error.code).to eq('unprocessable_entity')
          expect(error.details).to eq({ 'upstream_repository_id' => '01928f3a-7b2c-7d4e-8f5a-000000000001' })
        end
      end

      where(:refused_id) do
        ['01928F3A-7B2C-7D4E-8F5A-000000000001', 'not-a-uuid', ['01928f3a-7b2c-7d4e-8f5a-000000000001']]
      end

      with_them do
        it 'drops a refused upstream id that is not a canonical UUID, since details bypasses the redaction' do
          stub_request(:post, repositories_url).to_return(
            status: 422,
            body: { error: { code: 'unprocessable_entity', message: 'upstream repository is not eligible',
                             details: { upstream_repository_id: refused_id } } }.to_json,
            headers: json_headers
          )

          expect { create_virtual }.to raise_error(described_class::ApiError) do |error|
            expect(error.details).to be_nil
          end
        end
      end
    end

    context 'when the format signs its metadata' do
      let(:key_settings) { { signing_key_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' } }

      where(:format, :settings_keyword, :kind) do
        'rpm'    | :rpm_settings    | nil
        'rpm'    | :rpm_settings    | 'hosted'
        'debian' | :debian_settings | nil
        'debian' | :debian_settings | 'hosted'
      end

      with_them do
        it 'sends the signing key ids as the settings on a hosted create' do
          request = stub_request(:post, repositories_url)
            .with(body: { name: name, format: format, kind: kind, settings: key_settings }.compact)
            .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

          client.create_repository(slug: slug, name: name, format: format, kind: kind,
            settings_keyword => key_settings)

          expect(request).to have_been_requested
        end

        it 'refuses remote settings on a hosted create, without contacting AR', :aggregate_failures do
          request = stub_request(:post, repositories_url)

          expect do
            client.create_repository(slug: slug, name: name, format: format, kind: kind,
              settings: { url: 'https://upstream.example.test' })
          end.to raise_error(ArgumentError, 'settings is only accepted for a remote repository')
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end

        it 'omits the settings on a hosted create that carries none, so AR selects the default key' do
          request = stub_request(:post, repositories_url)
            .with(body: { name: name, format: format, kind: kind }.compact)
            .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

          client.create_repository(slug: slug, name: name, format: format, kind: kind)

          expect(request).to have_been_requested
        end

        it 'raises InvalidSigningKeyError when AR cannot use the key', :aggregate_failures do
          stub_request(:post, repositories_url).to_return(
            status: 422, body: error_envelope(code: 'invalid_signing_key').to_json, headers: json_headers
          )

          expect { client.create_repository(slug: slug, name: name, format: format, settings_keyword => key_settings) }
            .to raise_error(described_class::InvalidSigningKeyError) do |error|
            expect(error.status).to eq(422)
          end
        end
      end
    end

    context 'when the signing key settings do not fit the repository' do
      let(:key_settings) { { signing_key_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' } }

      where(:settings_keyword, :format, :kind, :message) do
        :rpm_settings    | 'maven'  | nil       | 'rpm_settings is only accepted for a hosted rpm repository'
        :rpm_settings    | 'maven'  | 'hosted'  | 'rpm_settings is only accepted for a hosted rpm repository'
        :rpm_settings    | 'maven'  | 'remote'  | 'rpm_settings is only accepted for a hosted rpm repository'
        :rpm_settings    | 'debian' | nil       | 'rpm_settings is only accepted for a hosted rpm repository'
        :rpm_settings    | 'rpm'    | 'remote'  | 'rpm_settings is only accepted for a hosted rpm repository'
        :rpm_settings    | 'rpm'    | 'virtual' | 'rpm_settings is only accepted for a hosted rpm repository'
        :debian_settings | 'maven'  | nil       | 'debian_settings is only accepted for a hosted debian repository'
        :debian_settings | 'rpm'    | nil       | 'debian_settings is only accepted for a hosted debian repository'
        :debian_settings | 'debian' | 'remote'  | 'debian_settings is only accepted for a hosted debian repository'
        :debian_settings | 'debian' | 'virtual' | 'debian_settings is only accepted for a hosted debian repository'
      end

      with_them do
        it 'refuses them without contacting AR', :aggregate_failures do
          request = stub_request(:post, repositories_url)

          expect do
            client.create_repository(slug: slug, name: name, format: format, kind: kind,
              settings_keyword => key_settings)
          end.to raise_error(ArgumentError, message)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when settings and rpm_settings are both supplied' do
      it 'refuses them without contacting AR', :aggregate_failures do
        request = stub_request(:post, repositories_url)

        expect do
          client.create_repository(slug: slug, name: name, format: 'rpm',
            settings: { url: 'https://upstream.example.test' }, rpm_settings: { signing_key_id: 'key-a' })
        end.to raise_error(ArgumentError, 'settings is only accepted for a remote repository')
        expect(request).not_to have_been_requested
      end
    end

    context 'when settings and kind disagree' do
      where(:kind) { [nil, 'hosted'] }

      with_them do
        it 'refuses a settings object on a hosted create, without contacting AR', :aggregate_failures do
          request = stub_request(:post, repositories_url)

          settings = { url: 'https://upstream.example.test' }

          expect { client.create_repository(slug: slug, name: name, format: 'maven', kind: kind, settings: settings) }
            .to raise_error(ArgumentError, 'settings is only accepted for a remote repository')
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end

      it 'refuses a settings object on a virtual rpm create, without contacting AR', :aggregate_failures do
        request = stub_request(:post, repositories_url)

        settings = { signing_key_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' }

        expect { client.create_repository(slug: slug, name: name, format: 'rpm', kind: 'virtual', settings: settings) }
          .to raise_error(ArgumentError, 'settings is only accepted for a remote repository')
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end

      it 'refuses a remote create that carries no settings, without contacting AR', :aggregate_failures do
        request = stub_request(:post, repositories_url)

        expect { client.create_repository(slug: slug, name: name, format: 'maven', kind: 'remote') }
          .to raise_error(ArgumentError, /required for a remote repository/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end
    end

    context 'when the slug contains a path separator' do
      let(:slug) { 'grp/x' }

      it 'percent-encodes the slug segment so it cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:post, "#{base_url}/api/v1/grp%2Fx/repositories")
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)
        traversed = stub_request(:post, "#{base_url}/api/v1/grp/x/repositories")

        client.create_repository(slug: slug, name: name, format: 'maven')

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when slug is blank or a bare dot-segment' do
      where(:slug) { [nil, '..'] }

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          expect { client.create_repository(slug: slug, name: name, format: 'maven') }
            .to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
        end
      end
    end

    context 'when name is a bare dot-segment' do
      let(:name) { '..' }

      it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
        request = stub_request(:post, repositories_url)

        expect { client.create_repository(slug: slug, name: name, format: 'maven') }
          .to raise_error(ArgumentError, /must not be a bare/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end
    end

    context 'when name contains dot segments without being one' do
      let(:name) { '../evil' }

      it 'sends the name through in the body rather than rejecting it' do
        request = stub_request(:post, repositories_url)
          .with(body: { name: name, format: 'maven' })
          .to_return(status: 201, body: repository_response.to_json, headers: json_headers)

        client.create_repository(slug: slug, name: name, format: 'maven')

        expect(request).to have_been_requested
      end
    end

    context 'when a required body field is blank' do
      where(:name, :format) do
        ''         | 'maven'
        'my-repo'  | ''
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_request(:post, repositories_url)

          expect { client.create_repository(slug: slug, name: name, format: format) }
            .to raise_error(ArgumentError, /is required/)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
      it_behaves_like 'rejecting an unexpected success body', status: 201, body: '[]', body_class: 'Array'
    end

    context 'when AR returns a mutation validation error' do
      it 'raises ApiError carrying the envelope code, message, status, and request_id', :aggregate_failures do
        stub_request(:post, repositories_url)
          .to_return(
            status: 422,
            body: error_envelope(code: 'unprocessable', message: 'name is taken', request_id: 'req-create').to_json,
            headers: json_headers
          )

        expect { client.create_repository(slug: slug, name: name, format: 'maven') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(422)
            expect(error.code).to eq('unprocessable')
            expect(error.message).to include('name is taken')
            expect(error.request_id).to eq('req-create')
          end
      end
    end

    context 'when AR returns 404 (the slug did not resolve to a namespace at AR)' do
      it 'raises ApiError rather than returning nil', :aggregate_failures do
        stub_request(:post, repositories_url)
          .to_return(status: 404, body: error_envelope(code: 'not_found').to_json, headers: json_headers)

        expect { client.create_repository(slug: slug, name: name, format: 'maven') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(404)
          end
      end
    end

    context 'when a transport failure occurs on the POST' do
      it 'does not retry and issues the POST exactly once', :aggregate_failures do
        stub_request(:post, repositories_url).to_timeout

        expect { client.create_repository(slug: slug, name: name, format: 'maven') }
          .to raise_error(described_class::UnavailableError)
        expect(a_request(:post, repositories_url)).to have_been_made.once
      end
    end
  end

  describe '#update_repository' do
    let(:perform) { client.update_repository(slug: slug, name: name, visibility: 'public') }
    let(:http_method) { :patch }
    let(:request_url) { repository_url }

    context 'when AR returns 200 with the updated repository' do
      it 'PATCHes only the mutable fields, attaches the Bearer credential, and returns the updated Repository',
        :aggregate_failures do
        request = stub_request(:patch, repository_url)
          .with(
            body: { visibility: 'public', description: 'Now public' },
            headers: { 'Authorization' => "Bearer #{token}" }
          )
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        result = client.update_repository(slug: slug, name: name, visibility: 'public', description: 'Now public')

        expect(result).to be_a(ArtifactRegistry::Repository)
        expect(request).to have_been_requested
      end

      it 'sends only the mutable fields the caller provided' do
        request = stub_request(:patch, repository_url)
          .with(body: { visibility: 'public' })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, visibility: 'public')

        expect(request).to have_been_requested
      end

      it 'sends an explicit nil description as JSON null rather than omitting it' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":null}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: nil)

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies remote settings' do
      it 'sends the settings object as the only field, so settings alone is a complete update' do
        settings = { url: 'https://upstream.example.test', cache_validity_hours: 24 }
        request = stub_request(:patch, repository_url)
          .with(body: { settings: settings })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: settings)

        expect(request).to have_been_requested
      end

      it 'sends the settings object beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: { visibility: 'public', settings: { url: 'https://upstream.example.test' } })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, visibility: 'public',
          settings: { url: 'https://upstream.example.test' })

        expect(request).to have_been_requested
      end

      it 'omits the credentials key the settings object carries none of, leaving the stored values alone' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"cache_validity_hours":24}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { cache_validity_hours: 24 })

        expect(request).to have_been_requested
      end

      it 'sends a credentials object the settings object carries, replacing the stored values' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"credentials":{"auth_token":"upstream-token"}}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { credentials: { auth_token: 'upstream-token' } })

        expect(request).to have_been_requested
      end

      it 'sends an explicit nil credentials as JSON null, which clears the stored values' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"credentials":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { credentials: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil settings, which AR rejects, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, settings: nil) }
          .to raise_error(ArgumentError, /settings must not be nil/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end

      it 'sends an empty settings object rather than reading it as no field at all' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: {})

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies rpm settings' do
      it 'sends the signing key ids as the settings, beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"rotated","settings":{"signing_key_id":"key-b","secondary_signing_key_id":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'rotated',
          rpm_settings: { signing_key_id: 'key-b', secondary_signing_key_id: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, rpm_settings: nil) }
          .to raise_error(ArgumentError, 'rpm_settings must not be nil')
        expect(request).not_to have_been_requested
      end

      it 'refuses settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, settings: { url: 'https://upstream.example.test' },
            rpm_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end
    end

    context 'when the caller supplies debian settings' do
      it 'sends the signing key ids as the settings, beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"rotated","settings":{"signing_key_id":"key-b","secondary_signing_key_id":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'rotated',
          debian_settings: { signing_key_id: 'key-b', secondary_signing_key_id: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, debian_settings: nil) }
          .to raise_error(ArgumentError, 'debian_settings must not be nil')
        expect(request).not_to have_been_requested
      end

      it 'refuses rpm settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, rpm_settings: { signing_key_id: 'key-b' },
            debian_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end

      it 'refuses settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, settings: { url: 'https://upstream.example.test' },
            debian_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end
    end

    context 'when the caller supplies an upstream list' do
      let(:update_with_list) do
        client.update_repository(slug: slug, name: name,
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000001])
      end

      it 'sends the ids as the only field, in the order given' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"upstream_repository_ids":["01928f3a-7b2c-7d4e-8f5a-000000000002",' \
                  '"01928f3a-7b2c-7d4e-8f5a-000000000001"]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name,
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000002 01928f3a-7b2c-7d4e-8f5a-000000000001])

        expect(request).to have_been_requested
      end

      it 'sends the list beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"Now virtual","upstream_repository_ids":' \
                  '["01928f3a-7b2c-7d4e-8f5a-000000000001"]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'Now virtual',
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000001])

        expect(request).to have_been_requested
      end

      it 'sends an empty list as an empty array, which dissociates every upstream' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"upstream_repository_ids":[]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, upstream_repository_ids: [])

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil list, which AR rejects, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, upstream_repository_ids: nil) }
          .to raise_error(ArgumentError, 'upstream_repository_ids must not be nil')
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end

      it 'raises ApiError carrying the upstream id AR refused', :aggregate_failures do
        stub_ar_patch(
          status: 422,
          body: error_envelope(code: 'unprocessable_entity', message: 'upstream repository is not eligible')
            .deep_merge(error: { details: { upstream_repository_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' } })
            .to_json
        )

        expect { update_with_list }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(422)
          expect(error.details).to eq({ 'upstream_repository_id' => '01928f3a-7b2c-7d4e-8f5a-000000000001' })
        end
      end

      it 'raises ApiError when AR refuses the list on a repository that is not virtual', :aggregate_failures do
        stub_ar_patch(status: 400,
          body: error_envelope(code: 'bad_request', message: 'not a virtual repository').to_json)

        expect { update_with_list }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(400)
          expect(error.details).to be_nil
        end
      end
    end

    context 'when the caller provides no mutable field' do
      it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name) }
          .to raise_error(ArgumentError, /at least one mutable field is required/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end
    end

    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
      it_behaves_like 'rejecting an unexpected success body', status: 200, body: '"nope"', body_class: 'String'
    end

    context 'when the name contains path traversal characters' do
      let(:name) { '../evil' }

      it 'percent-encodes the name segment so it cannot traverse', :aggregate_failures do
        encoded = stub_request(:patch, "#{base_url}/api/v1/#{slug}/repositories/..%2Fevil")
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)
        traversed = stub_request(:patch, "#{base_url}/api/v1/#{slug}/evil")

        client.update_repository(slug: slug, name: name, visibility: 'public')

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when slug or name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | ''
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
            .to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
        end
      end
    end

    context 'when AR returns 404' do
      it 'raises ApiError (a genuine not-found), unlike the idempotent delete', :aggregate_failures do
        stub_ar_patch(status: 404, body: error_envelope(code: 'not_found', request_id: 'req-404').to_json)

        expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(404)
            expect(error.request_id).to eq('req-404')
          end
      end
    end

    context 'when AR returns a mutation validation error' do
      it 'raises ApiError carrying the envelope', :aggregate_failures do
        stub_ar_patch(status: 422, body: error_envelope(code: 'unprocessable', message: 'invalid update').to_json)

        expect { client.update_repository(slug: slug, name: name, description: 'x') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(422)
            expect(error.message).to include('invalid update')
          end
      end
    end

    context 'when a transport failure occurs on the PATCH' do
      it 'does not retry and issues the PATCH exactly once', :aggregate_failures do
        stub_request(:patch, repository_url).to_timeout

        expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
          .to raise_error(described_class::UnavailableError)
        expect(a_request(:patch, repository_url)).to have_been_made.once
      end
    end
  end

  describe '#delete_repository' do
    subject(:result) { client.delete_repository(slug: slug, name: name) }

    context 'when AR returns 204' do
      it 'issues a destructive DELETE with the Bearer credential and returns true', :aggregate_failures do
        request = stub_request(:delete, repository_url)
          .with(headers: { 'Authorization' => "Bearer #{token}" }, query: { destructive: 'true' })
          .to_return(status: 204, body: '', headers: json_headers)

        expect(result).to be(true)
        expect(request).to have_been_requested
      end
    end

    context 'when AR returns 202 because the repository still held artifacts' do
      it 'returns true' do
        stub_ar_delete(status: 202)

        expect(result).to be(true)
      end
    end

    context 'when AR answers another 2xx' do
      it 'raises UnavailableError rather than reading it as a delete' do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 200, body: '{}')

        expect { result }.to raise_error(described_class::UnavailableError, /unexpected success response/)
      end
    end

    context 'when AR returns 404 (idempotent delete)' do
      it 'returns false without a report when the envelope confirms the not-found', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 404, body: error_envelope(code: 'not_found').to_json)

        expect(result).to be(false)
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'raises ApiError when the 404 body is empty', :aggregate_failures do
        stub_ar_delete(status: 404, body: '')

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(404)
          expect(error.code).to be_nil
        end
      end

      it 'raises ApiError when an intermediary returns an HTML 404 with no error envelope' do
        stub_request(:delete, repository_url)
          .with(query: { destructive: 'true' })
          .to_return(status: 404, body: '<html>404 Not Found</html>', headers: { 'Content-Type' => 'text/html' })

        expect { result }.to raise_error(described_class::ApiError)
      end
    end

    context 'when AR returns 409' do
      it 'raises ApiError without a report rather than treating it as a successful delete', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 409, body: error_envelope(code: 'conflict', message: 'not empty').to_json)

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(409)
          expect(error.message).to include('not empty')
        end
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end
    end

    context 'when AR returns 400 because the delete contract no longer accepts the request' do
      it 'reports the rejection to error tracking and raises ApiError', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(
          status: 400,
          body: error_envelope(code: 'bad_request', message: 'destructive is required', request_id: 'req-400').to_json
        )

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(400)
          expect(error.code).to eq('bad_request')
        end
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
          instance_of(described_class::ApiError),
          hash_including(url: base_url, method: :delete, status: 400, code: 'bad_request', request_id: 'req-400',
            slug: slug)
        )
      end
    end

    context 'when the name contains a path separator' do
      let(:name) { 'evil/segment' }

      it 'percent-encodes the name segment so it cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:delete, "#{base_url}/api/v1/#{slug}/repositories/evil%2Fsegment")
          .with(query: { destructive: 'true' })
          .to_return(status: 204, body: '', headers: json_headers)
        traversed = stub_request(:delete, "#{base_url}/api/v1/#{slug}/evil/segment")

        result

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when slug or name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          expect { result }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
        end
      end
    end

    context 'when a transport failure occurs on the DELETE' do
      before do
        stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)
      end

      # DELETE left faraday-retry's allowlist so a replayed eviction cannot report 404 for a delete
      # that succeeded. The cost lands here: a lost response on a successful repository delete now
      # raises instead of being recovered by the replay's 404.
      it 'does not retry and issues the DELETE exactly once', :aggregate_failures do
        stub_request(:delete, repository_url).with(query: { destructive: 'true' }).to_timeout

        expect { result }.to raise_error(described_class::UnavailableError)
        expect(a_request(:delete, repository_url).with(query: { destructive: 'true' })).to have_been_made.once
      end
    end
  end

  def stub_ar_get(status:, body: '')
    stub_request(:get, repository_url).to_return(status: status, body: body, headers: json_headers)
  end

  def stub_ar_patch(status:, body: '')
    stub_request(:patch, repository_url).to_return(status: status, body: body, headers: json_headers)
  end

  def stub_ar_delete(status:, body: '')
    stub_request(:delete, repository_url)
      .with(query: { destructive: 'true' })
      .to_return(status: status, body: body, headers: json_headers)
  end

  def stub_ar_list(body:, headers: json_headers)
    stub_request(:get, request_url).to_return(status: 200, body: body, headers: headers)
  end

  def repository_permissions
    ArtifactRegistry::Permissions::Verdicts::REPOSITORY_ACTIONS.index_with(true).merge('delete_repository' => false)
  end

  def namespace_permissions
    ArtifactRegistry::Permissions::Verdicts::NAMESPACE_ACTIONS.index_with(true).merge('delete_repository' => false)
  end
end
