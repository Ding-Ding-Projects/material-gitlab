# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Applications, :aggregate_failures, :api, :with_current_organization, feature_category: :system_access do
  let_it_be(:admin) { create(:admin) }
  let_it_be(:user) { create(:user) }
  let_it_be(:scopes) { 'api' }
  let_it_be(:path) { "/applications" }
  let!(:application) { create(:application, name: 'another_application', owner: nil, redirect_uri: 'http://other_application.url', scopes: scopes, organization: current_organization) }

  describe 'POST /applications' do
    it_behaves_like 'POST request permissions for admin mode' do
      let(:params) { { name: 'application_name', redirect_uri: 'http://application.url', scopes: 'api' } }
    end

    context 'authenticated and authorized user' do
      it_behaves_like 'authorizing granular token permissions', :create_oauth_application do
        let(:user) { admin }
        let(:boundary_object) { :instance }
        let(:request) do
          post api(path, personal_access_token: pat), params: {
            name: 'application_name', redirect_uri: 'http://application.url', scopes: 'granular',
            granular_scopes: [{ access: 'instance', permissions: ['create_oauth_application'] }]
          }, as: :json
        end
      end

      it 'creates and returns an OAuth application' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: scopes }
        end.to change { Authn::OauthApplication.count }.by 1

        application = Authn::OauthApplication.find_by(name: 'application_name', redirect_uri: 'http://application.url')

        expect(json_response).to be_a Hash
        expect(json_response['application_id']).to eq application.uid
        expect(application.secret_matches?(json_response['secret'])).to be(true)
        expect(json_response['callback_url']).to eq application.redirect_uri
        expect(json_response['confidential']).to eq application.confidential
        expect(application.scopes.to_s).to eq('api')
      end

      it 'sets organization_id from Current.organization' do
        post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: scopes }

        application = Authn::OauthApplication.find_by(name: 'application_name', redirect_uri: 'http://application.url')
        expect(application.organization_id).to eq(current_organization.id)
      end

      it 'does not allow creating an application with the wrong redirect_uri format' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://', scopes: scopes }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response).to be_a Hash
        expect(json_response['message']['redirect_uri'][0]).to eq('must be a valid URI.')
      end

      it 'does not allow creating an application with a forbidden URI format' do
        expect do
          post api(path, admin, admin_mode: true),
            params: { name: 'application_name', redirect_uri: 'javascript://alert()', scopes: scopes }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response).to be_a Hash
        expect(json_response['message']['redirect_uri'][0]).to eq('is forbidden by the server.')
      end

      it 'does not allow creating an application without a name' do
        expect do
          post api(path, admin, admin_mode: true), params: { redirect_uri: 'http://application.url', scopes: scopes }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response).to be_a Hash
        expect(json_response['error']).to eq('name is missing')
      end

      it 'does not allow creating an application without a redirect_uri' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', scopes: scopes }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response).to be_a Hash
        expect(json_response['error']).to eq('redirect_uri is missing')
      end

      it 'does not allow creating an application without specifying `scopes`' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url' }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response).to be_a Hash
        expect(json_response['error']).to eq('scopes is missing, scopes is empty')
      end

      it 'does not allow creating an application with blank `scopes`' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: '' }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['error']).to eq('scopes is empty')
      end

      it 'does not allow creating an application with invalid `scopes`' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: 'non_existent_scope' }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['message']['scopes'][0]).to eq('doesn\'t match those configured on the server.')
      end

      context 'multiple scopes' do
        it 'creates an application with multiple `scopes` when each scope specified is separated by a space' do
          expect do
            post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: 'api read_user' }
          end.to change { Authn::OauthApplication.count }.by 1

          application = Authn::OauthApplication.last

          expect(response).to have_gitlab_http_status(:created)
          expect(application.scopes.to_s).to eq('api read_user')
        end

        it 'does not allow creating an application with multiple `scopes` when one of the scopes is invalid' do
          expect do
            post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: 'api non_existent_scope' }
          end.not_to change { Authn::OauthApplication.count }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']['scopes'][0]).to eq('doesn\'t match those configured on the server.')
        end
      end

      it 'defaults to creating an application with confidential' do
        expect do
          post api(path, admin, admin_mode: true), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: scopes, confidential: nil }
        end.to change { Authn::OauthApplication.count }.by(1)

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response).to be_a Hash
        expect(json_response['callback_url']).to eq('http://application.url')
        expect(json_response['confidential']).to be true
      end

      context 'with granular_scopes' do
        let_it_be(:group) { create(:group) }
        let_it_be(:project) { create(:project, group: group) }

        let(:base_params) { { name: 'application_name', redirect_uri: 'http://application.url', scopes: scopes } }
        let(:granular_scopes) do
          [
            { access: 'user', permissions: ['execute_mcp_tool'] },
            { access: 'selected_memberships', permissions: ['read_job'],
              group_ids: [group.id], project_ids: [project.id] }
          ]
        end

        let(:params) { base_params.merge(granular_scopes: granular_scopes) }

        subject(:create_application) { post api(path, admin, admin_mode: true), params: params }

        shared_examples 'rejects the declaration' do |status, message|
          it "returns #{status} and creates nothing" do
            expect { create_application }
              .to not_change { Authn::OauthApplication.count }
              .and not_change { Authz::GranularScope.count }

            expect(response).to have_gitlab_http_status(status)
            expect(json_response['message']).to eq(message)
          end
        end

        it 'creates the application and declares its granular scopes' do
          expect { create_application }
            .to change { Authn::OauthApplication.count }.by(1)
            .and change { Authz::GranularScope.count }.by(3)

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response).not_to have_key('warnings')
          expect(json_response['scopes']).to contain_exactly('api', 'granular')
          expect(json_response['granular_scopes']).to contain_exactly(
            a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
              'group_id' => nil, 'project_id' => nil),
            a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
              'group_id' => group.id, 'project_id' => nil),
            a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
              'group_id' => nil, 'project_id' => project.id)
          )

          application = Authn::OauthApplication.find(json_response['id'])
          expect(application.granular_scopes.map(&:namespace_id))
            .to contain_exactly(nil, group.id, project.project_namespace_id)
        end

        context 'when no user-level scope grants execute_mcp_tool' do
          let(:granular_scopes) { [{ access: 'instance', permissions: ['read_member_role'] }] }

          it 'creates the application with a warning' do
            create_application

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['warnings']).to contain_exactly(
              'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
            )
          end
        end

        context 'when granular_scopes is an empty array' do
          let(:granular_scopes) { [] }

          it 'creates the application without granular scopes' do
            post api(path, admin, admin_mode: true), params: params, as: :json

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['granular_scopes']).to eq([])
            expect(json_response['scopes']).to eq(['api'])
            expect(json_response).not_to have_key('warnings')
          end
        end

        context 'when the granular_oauth_tokens feature flag is disabled' do
          before do
            stub_feature_flags(granular_oauth_tokens: false)
          end

          it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'

          it 'still creates an application when granular_scopes is not sent' do
            expect { post api(path, admin, admin_mode: true), params: base_params }
              .to change { Authn::OauthApplication.count }.by(1)

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response).not_to have_key('granular_scopes')
          end
        end

        context 'with personal_projects access' do
          let(:granular_scopes) { [{ access: 'personal_projects', permissions: ['read_job'] }] }

          it 'returns 400 from parameter validation and creates nothing' do
            expect { create_application }
              .to not_change { Authn::OauthApplication.count }
              .and not_change { Authz::GranularScope.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['error']).to eq('granular_scopes[0][access] does not have a valid value')
          end
        end

        context 'with a deprecated permission' do
          include_context 'with a deprecated assignable permission'

          let(:granular_scopes) { [{ access: 'instance', permissions: %w[read_job view_job] }] }

          it_behaves_like 'rejects the declaration', :bad_request,
            'The permission view_job is deprecated. Use read_job instead.'

          context 'when it is retired' do
            let(:granular_scopes) { [{ access: 'instance', permissions: %w[read_job read_retired_job] }] }

            it_behaves_like 'rejects the declaration', :bad_request,
              'The permission read_retired_job is deprecated and can no longer be assigned.'
          end
        end

        context 'with two scopes for the same group' do
          let(:granular_scopes) do
            [
              { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id] },
              { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id] }
            ]
          end

          it_behaves_like 'rejects the declaration', :bad_request,
            'The application cannot have multiple granular scopes for the same namespace'
        end

        context 'with more groups and projects than an application can declare' do
          let_it_be(:other_groups) { create_list(:group, 2) }
          let(:max_resources) { 2 }

          let(:granular_scopes) do
            [{ access: 'selected_memberships', permissions: ['read_job'],
               group_ids: other_groups.map(&:id), project_ids: [project.id] }]
          end

          before do
            stub_const('Authz::OauthApplicationGranularScopes::DeclareService::MAX_RESOURCES', max_resources)
          end

          it 'returns 400 and creates nothing', :aggregate_failures do
            expect { create_application }
              .to not_change { Authn::OauthApplication.count }
              .and not_change { Authz::GranularScope.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include("at most #{max_resources} groups and projects")
          end

          context 'when the declaration is at the limit' do
            let(:granular_scopes) do
              [{ access: 'selected_memberships', permissions: ['read_job'], group_ids: other_groups.map(&:id) }]
            end

            it 'creates the application' do
              expect { create_application }
                .to change { Authn::OauthApplication.count }.by(1)
                .and change { Authz::GranularScope.count }.by(max_resources)

              expect(response).to have_gitlab_http_status(:created)
            end
          end
        end

        context 'with selected_memberships access naming only unknown groups' do
          let(:granular_scopes) do
            [{ access: 'selected_memberships', permissions: ['read_job'], group_ids: [non_existing_record_id] }]
          end

          it_behaves_like 'rejects the declaration', :not_found,
            'A selected group or project cannot be a boundary for this application.'
        end

        context 'with a group from another organization' do
          let_it_be(:other_organization_group) { create(:group, organization: create(:organization)) }

          let(:granular_scopes) do
            [{ access: 'selected_memberships', permissions: ['read_job'], group_ids: [other_organization_group.id] }]
          end

          it 'returns 400 with the organization mismatch and creates nothing' do
            expect { create_application }
              .to not_change { Authn::OauthApplication.count }
              .and not_change { Authz::GranularScope.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('organization must match')
          end
        end

        context 'with an invalid access value' do
          let(:granular_scopes) { [{ access: 'everything', permissions: ['read_job'] }] }

          it 'returns a parameter validation error' do
            expect { create_application }.not_to change { Authn::OauthApplication.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['error']).to include('does not have a valid value')
          end
        end

        context 'when the application itself is invalid' do
          let(:params) { base_params.merge(redirect_uri: 'http://', granular_scopes: granular_scopes) }

          it 'returns the model validation error and declares nothing' do
            expect { create_application }.not_to change { Authz::GranularScope.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']['redirect_uri'][0]).to eq('must be a valid URI.')
          end
        end

        context 'when authenticating with a granular token' do
          let_it_be(:calling_token) do
            create(:granular_pat, user: admin, boundary: ::Authz::Boundary.for(:instance),
              permissions: [:create_oauth_application])
          end

          let(:params) { base_params.merge(scopes: 'granular', granular_scopes: granular_scopes) }

          subject(:create_application) { post api(path, personal_access_token: calling_token), params: params }

          context 'when the request carries legacy scopes' do
            let(:params) { base_params.merge(granular_scopes: granular_scopes) }

            it 'returns 403 and creates nothing' do
              expect { create_application }.not_to change { Authn::OauthApplication.count }

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']['base'])
                .to contain_exactly('A granular token cannot add legacy scopes to an application.')
            end
          end

          context 'when the requested scopes exceed the token' do
            let(:granular_scopes) { [{ access: 'instance', permissions: ['read_member_role'] }] }

            it_behaves_like 'rejects the declaration', :forbidden,
              'A granular token can only create tokens with equal or lesser permissions.'
          end

          context 'when the requested scopes fit within the token' do
            let(:granular_scopes) { [{ access: 'instance', permissions: ['create_oauth_application'] }] }

            it 'creates the application' do
              expect { create_application }.to change { Authn::OauthApplication.count }.by(1)

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['granular_scopes']).to contain_exactly(
                a_hash_including('access' => 'instance', 'permissions' => ['create_oauth_application'])
              )
            end
          end
        end
      end
    end

    context 'authorized user without authorization' do
      it 'does not create application' do
        expect do
          post api(path, user), params: { name: 'application_name', redirect_uri: 'http://application.url', scopes: scopes }
        end.not_to change { Authn::OauthApplication.count }
      end
    end

    context 'non-authenticated user' do
      it 'does not create application' do
        expect do
          post api(path), params: { name: 'application_name', redirect_uri: 'http://application.url' }
        end.not_to change { Authn::OauthApplication.count }

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end

  describe 'GET /applications' do
    it_behaves_like 'GET request permissions for admin mode'

    it_behaves_like 'authorizing granular token permissions', :read_oauth_application do
      let(:user) { admin }
      let(:boundary_object) { :instance }
      let(:request) { get api(path, personal_access_token: pat) }
    end

    it 'can list application' do
      get api(path, admin, admin_mode: true)

      expect(json_response).to be_a(Array)
    end

    it 'returns scopes as an array' do
      get api(path, admin, admin_mode: true)

      expect(json_response).to be_a(Array)
      expect(json_response.first['scopes']).to eq(['api'])
    end

    it 'returns multiple scopes as an array' do
      application.update!(scopes: 'api read_user')
      get api(path, admin, admin_mode: true)

      expect(json_response.first['scopes']).to eq(%w[api read_user])
    end

    it 'does not expose granular_scopes' do
      get api(path, admin, admin_mode: true)

      expect(json_response.first).not_to have_key('granular_scopes')
    end

    context 'non-authenticated user' do
      it 'cannot list application' do
        get api(path)

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end

  describe 'PUT /applications/:id' do
    let(:application_path) { "#{path}/#{application.id}" }

    context 'user authorization' do
      let!(:path) { "/applications/#{application.id}" }

      it_behaves_like 'PUT request permissions for admin mode' do
        let(:params) { { name: 'renamed_application' } }
      end
    end

    context 'authenticated and authorized user' do
      it_behaves_like 'authorizing granular token permissions', :update_oauth_application do
        let(:user) { admin }
        let(:boundary_object) { :instance }
        let(:request) do
          put api(application_path, personal_access_token: pat), params: { name: 'renamed_application' }
        end
      end

      it 'updates the name and scopes and keeps the redirect URI and confidential' do
        put api(application_path, admin, admin_mode: true),
          params: { name: 'renamed_application', scopes: 'read_user email', redirect_uri: 'http://new.url',
                    confidential: false }

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).to include(
          'id' => application.id,
          'application_id' => application.uid,
          'application_name' => 'renamed_application',
          'callback_url' => 'http://other_application.url',
          'confidential' => true,
          'scopes' => %w[read_user email]
        )
        expect(json_response).not_to have_key('secret')
        expect(json_response).not_to have_key('warnings')
        expect(application.reload).to have_attributes(name: 'renamed_application',
          redirect_uri: 'http://other_application.url', confidential: true)
        expect(application.scopes.to_a).to contain_exactly('read_user', 'email')
      end

      it 'returns the validation error when the name is blank' do
        put api(application_path, admin, admin_mode: true), params: { name: '' }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['message']['name']).to be_present
        expect(application.reload.name).to eq('another_application')
      end

      it 'returns 404 for an application that does not exist' do
        put api("#{path}/#{non_existing_record_id}", admin, admin_mode: true), params: { name: 'renamed' }

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'returns 403 for a dynamically registered application' do
        dynamic_application = create(:oauth_application, :dynamic, name: 'dynamic_application')

        put api("#{path}/#{dynamic_application.id}", admin, admin_mode: true), params: { name: 'renamed' }

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(dynamic_application.reload.name).to eq('dynamic_application')
      end

      it 'returns 404 for an application that is not an instance application' do
        user_application = create(:oauth_application, owner: user)

        put api("#{path}/#{user_application.id}", admin, admin_mode: true), params: { name: 'renamed' }

        expect(response).to have_gitlab_http_status(:not_found)
        expect(user_application.reload.name).not_to eq('renamed')
      end

      context 'with granular_scopes' do
        let_it_be(:group) { create(:group) }
        let_it_be(:project) { create(:project, group: group) }

        let!(:application) do
          create(:oauth_application, :granular, :without_owner, name: 'another_application',
            redirect_uri: 'http://other_application.url', scopes: scopes, organization: current_organization,
            permissions: :read_member_role)
        end

        let(:granular_scopes) do
          [
            { access: 'user', permissions: ['execute_mcp_tool'] },
            { access: 'selected_memberships', permissions: ['read_job'],
              group_ids: [group.id], project_ids: [project.id] }
          ]
        end

        let(:params) { { name: 'renamed_application', granular_scopes: granular_scopes } }

        subject(:update_application) { put api(application_path, admin, admin_mode: true), params: params, as: :json }

        def declared
          application.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id] }
        end

        shared_examples 'rejects the declaration' do |status, message|
          it "returns #{status} and changes nothing" do
            update_application

            expect(response).to have_gitlab_http_status(status)
            expect(json_response['message']).to eq(message)
            expect(application.reload.name).to eq('another_application')
            expect(declared).to contain_exactly(['instance', nil])
          end
        end

        it 'updates the attributes and replaces the declared set' do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['application_name']).to eq('renamed_application')
          expect(json_response['scopes']).to contain_exactly('api', 'granular')
          expect(json_response).not_to have_key('warnings')
          expect(json_response['granular_scopes']).to contain_exactly(
            a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
              'group_id' => nil, 'project_id' => nil),
            a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
              'group_id' => group.id, 'project_id' => nil),
            a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
              'group_id' => nil, 'project_id' => project.id)
          )
          expect(declared).to contain_exactly(['user', nil], ['selected_memberships', group.id],
            ['selected_memberships', project.project_namespace_id])
        end

        it 'records the change of the declared set' do
          allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(name: 'oauth_application_granular_scopes_updated', author: admin, target: application)
          ).and_call_original

          update_application
        end

        it 'keeps the declared set when granular_scopes is not sent' do
          put api(application_path, admin, admin_mode: true), params: { name: 'renamed_application' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['granular_scopes']).to contain_exactly(
            a_hash_including('access' => 'instance', 'permissions' => ['read_member_role'])
          )
          expect(declared).to contain_exactly(['instance', nil])
        end

        context 'when no user-level scope grants execute_mcp_tool' do
          let(:granular_scopes) { [{ access: 'instance', permissions: ['read_job'] }] }

          it 'updates the application with a warning' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['warnings']).to contain_exactly(
              'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
            )
          end
        end

        context 'when granular_scopes is an empty array' do
          let(:granular_scopes) { [] }

          it 'clears the declared set and the granular scope' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['granular_scopes']).to eq([])
            expect(json_response['scopes']).to eq(['api'])
            expect(declared).to be_empty
          end

          context 'when the application has no legacy scopes' do
            let!(:application) do
              create(:oauth_application, :granular, :without_owner, name: 'another_application', scopes: '',
                organization: current_organization, permissions: :read_member_role)
            end

            it 'refuses because the application would keep no scopes' do
              update_application

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']['base']).to contain_exactly("Scopes can't be blank")
              expect(declared).to contain_exactly(['instance', nil])
            end
          end
        end

        context 'when the granular_oauth_tokens feature flag is disabled' do
          before do
            stub_feature_flags(granular_oauth_tokens: false)
          end

          it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'

          context 'when granular_scopes is an empty array' do
            let(:granular_scopes) { [] }

            it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'
          end

          it 'still updates the application when granular_scopes is not sent' do
            put api(application_path, admin, admin_mode: true), params: { name: 'renamed_application' }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['application_name']).to eq('renamed_application')
            expect(json_response).not_to have_key('granular_scopes')
          end
        end

        context 'with personal_projects access' do
          let(:granular_scopes) { [{ access: 'personal_projects', permissions: ['read_job'] }] }

          it 'returns 400 from parameter validation and changes nothing' do
            update_application

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['error']).to eq('granular_scopes[0][access] does not have a valid value')
            expect(application.reload.name).to eq('another_application')
            expect(declared).to contain_exactly(['instance', nil])
          end
        end

        context 'with two scopes for the same group' do
          let(:granular_scopes) do
            [
              { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id] },
              { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id] }
            ]
          end

          it_behaves_like 'rejects the declaration', :bad_request,
            'The application cannot have multiple granular scopes for the same namespace'
        end

        context 'with an invalid access value' do
          let(:granular_scopes) { [{ access: 'everything', permissions: ['read_job'] }] }

          it 'returns a parameter validation error' do
            update_application

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['error']).to include('does not have a valid value')
            expect(application.reload.name).to eq('another_application')
          end
        end

        context 'when authenticating with a granular token' do
          let_it_be(:calling_token) do
            create(:granular_pat, user: admin, boundary: ::Authz::Boundary.for(:instance),
              permissions: [:update_oauth_application])
          end

          subject(:update_application) do
            put api(application_path, personal_access_token: calling_token), params: params, as: :json
          end

          context 'when the requested scopes exceed the token' do
            let(:granular_scopes) { [{ access: 'instance', permissions: ['read_member_role'] }] }

            it_behaves_like 'rejects the declaration', :forbidden,
              'A granular token can only create tokens with equal or lesser permissions.'
          end

          shared_examples 'refuses the escalation' do
            it 'returns 403 and changes nothing' do
              update_application

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']['base']).to contain_exactly(
                'A granular token cannot clear the granular scopes of an application or add legacy scopes to it.'
              )
              expect(application.reload.scopes.to_a).to contain_exactly('api', 'granular')
              expect(declared).to contain_exactly(['instance', nil])
            end
          end

          context 'when the update clears the declared set' do
            let(:granular_scopes) { [] }

            it_behaves_like 'refuses the escalation'
          end

          context 'when the update adds legacy scopes' do
            let(:params) { { scopes: 'api sudo admin_mode' } }

            it_behaves_like 'refuses the escalation'
          end

          context 'when the requested scopes fit within the token' do
            let(:granular_scopes) { [{ access: 'instance', permissions: ['update_oauth_application'] }] }

            it 'updates the application' do
              update_application

              expect(response).to have_gitlab_http_status(:ok)
              expect(json_response['granular_scopes']).to contain_exactly(
                a_hash_including('access' => 'instance', 'permissions' => ['update_oauth_application'])
              )
            end
          end
        end
      end
    end

    context 'authorized user without authorization' do
      it 'does not update the application' do
        put api("#{path}/#{application.id}", user), params: { name: 'renamed_application' }

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(application.reload.name).to eq('another_application')
      end
    end

    context 'non-authenticated user' do
      it 'does not update the application' do
        put api("#{path}/#{application.id}"), params: { name: 'renamed_application' }

        expect(response).to have_gitlab_http_status(:unauthorized)
        expect(application.reload.name).to eq('another_application')
      end
    end
  end

  describe 'DELETE /applications/:id' do
    context 'user authorization' do
      let!(:path) { "/applications/#{application.id}" }

      it_behaves_like 'DELETE request permissions for admin mode'
    end

    context 'authenticated and authorized user' do
      it_behaves_like 'authorizing granular token permissions', :delete_oauth_application do
        let(:user) { admin }
        let(:boundary_object) { :instance }
        let(:request) { delete api("#{path}/#{application.id}", personal_access_token: pat) }
      end

      it 'can delete an application' do
        expect do
          delete api("#{path}/#{application.id}", admin, admin_mode: true)
        end.to change { Authn::OauthApplication.count }.by(-1)
      end

      it 'cannot delete non-existing application' do
        delete api("#{path}/#{non_existing_record_id}", admin, admin_mode: true)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'non-authenticated user' do
      it 'cannot delete an application' do
        delete api("#{path}/#{application.id}")

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end

  describe "POST /application/:id/renew-secret" do
    let(:path) { "/applications/#{application.id}/renew-secret" }

    context 'user authorization' do
      it_behaves_like 'POST request permissions for admin mode' do
        let(:params) { {} }
      end
    end

    context 'authenticated and authorized user' do
      it_behaves_like 'authorizing granular token permissions', :renew_secret_oauth_application do
        let(:user) { admin }
        let(:boundary_object) { :instance }
        let(:request) { post api(path, personal_access_token: pat) }
      end

      it 'can renew a secret token' do
        application = Authn::OauthApplication.last
        post api(path, admin, admin_mode: true), params: {}

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['secret']).not_to be_nil
        expect(application.secret_matches?(json_response['secret'])).not_to be(true)
      end

      it 'return 404 when application_id not found' do
        post api("/applications/#{non_existing_record_id}/renew-secret", admin, admin_mode: true)
        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'return 400 when the operation is failed' do
        allow_next_instance_of(ApplicationsFinder) do |finder|
          allow(finder).to receive(:execute).and_return(application)
        end
        errors = ActiveModel::Errors.new(application)
        errors.add(:name, 'Error 1')
        allow(application).to receive_messages(renew_secret: true, valid?: false, errors: errors)

        post api(path, admin, admin_mode: true)

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end

    context 'non-authenticated user' do
      it 'cannot renew a secret token' do
        post api(path)

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end
end
