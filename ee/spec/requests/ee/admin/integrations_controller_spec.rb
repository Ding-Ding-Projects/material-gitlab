# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Admin::IntegrationsController, :with_current_organization, :enable_admin_mode,
  feature_category: :value_stream_management do
  describe 'Workday integration' do
    let_it_be(:admin) { create(:admin) }
    let_it_be(:group) { create(:group, organization: current_organization) }
    let_it_be(:project) { create(:project, group: group) }

    let(:params) do
      {
        integration: {
          active: true,
          people_report_url: 'https://workday.example.com/people',
          workforce_units_report_url: 'https://workday.example.com/units',
          token_url: 'https://workday.example.com/token',
          client_id: 'client-id',
          client_secret: 'client-secret',
          refresh_token: 'refresh-token'
        }
      }
    end

    before do
      stub_licensed_features(workforce_hierarchies: true)
      sign_in(admin)
    end

    def expect_audit(action)
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(a_hash_including(
        name: "integration_#{action}", author: admin, scope: an_instance_of(::Gitlab::Audit::InstanceScope),
        message: "Workday integration was #{action}"
      ))
    end

    shared_examples 'hidden Workday integration' do
      it 'does not show the settings form' do
        get edit_admin_application_settings_integration_path('workday')

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'does not save the settings' do
        expect { put admin_application_settings_integration_path('workday'), params: params }
          .not_to change { Integrations::Workday.count }

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'does not test the connection' do
        put test_admin_application_settings_integration_path('workday'), params: params

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'does not reset the settings' do
        post reset_admin_application_settings_integration_path('workday')

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it 'shows the settings form without the tab for custom settings', :aggregate_failures do
      get edit_admin_application_settings_integration_path('workday')

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).not_to include(s_('Integrations|Projects using custom settings'))
    end

    it 'creates the integration on the instance without copying it to groups or projects', :sidekiq_inline,
      :aggregate_failures do
      expect_audit(:created)

      expect { put admin_application_settings_integration_path('workday'), params: params }
        .to change { Integrations::Workday.count }.by(1)

      expect(Integrations::Workday.sole).to have_attributes(
        instance: true, organization_id: current_organization.id, group_id: nil, client_id: 'client-id'
      )
      expect(group.integrations).to be_empty
      expect(project.integrations).to be_empty
    end

    it 'does not start a sync' do
      expect(Workforce::SyncHierarchiesWorker).not_to receive(:perform_async)

      put admin_application_settings_integration_path('workday'), params: params

      expect(Integrations::Workday.sole).to be_activated
    end

    context 'when the integration exists' do
      let_it_be_with_reload(:integration) do
        create(:workday_integration, :instance, group: nil, organization: current_organization)
      end

      it 'records an audit event on update' do
        expect_audit(:updated)

        put admin_application_settings_integration_path('workday'), params: { integration: { client_id: 'other' } }

        expect(integration.reload.client_id).to eq('other')
      end

      it 'does not record an audit event when the update fails' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        put admin_application_settings_integration_path('workday'), params: { integration: { client_id: '' } }

        expect(integration.reload.client_id).to eq('workday-client-id')
      end

      it 'records an audit event on delete', :aggregate_failures do
        expect_audit(:deleted)

        expect { post reset_admin_application_settings_integration_path('workday') }
          .to change { Integrations::Workday.count }.by(-1)

        expect(flash[:notice]).to eq(s_('Integrations|This integration was reset.'))
      end

      it 'deletes the workforce hierarchy of the organization before the integration', :aggregate_failures do
        hierarchy = create(:workforce_hierarchy, :instance_level, organization: current_organization,
          integration: integration)
        membership = create(:workforce_unit_membership, unit: create(:workforce_unit, hierarchy: hierarchy))
        defect = create(:workforce_sync_defect, hierarchy: hierarchy)

        expect_next_found_instance_of(Integrations::Workday) do |workday|
          expect(workday).to receive(:delete_workforce_hierarchy).ordered.and_call_original
          expect(workday).to receive(:destroy!).ordered.and_call_original
        end

        post reset_admin_application_settings_integration_path('workday')

        expect(Workforce::Hierarchy.where(id: hierarchy.id)).to be_empty
        expect(Workforce::Person.where(id: membership.workforce_person_id)).to be_empty
        expect(Workforce::Unit.where(id: membership.workforce_unit_id)).to be_empty
        expect(Workforce::UnitMembership.where(id: membership.id)).to be_empty
        expect(Workforce::SyncDefect.where(id: defect.id)).to be_empty
      end

      describe 'connection test' do
        let(:test_path) { test_admin_application_settings_integration_path('workday') }

        before do
          stub_request(:post, integration.token_url)
            .with(basic_auth: [integration.client_id, integration.client_secret])
            .to_return(status: 200, body: { access_token: 'access-token' }.to_json)
          stub_request(:get, integration.people_report_url)
            .to_return(status: 200, body: fixture_file('workforce/workday/people_report.json', dir: 'ee'))
          stub_request(:get, integration.workforce_units_report_url)
            .to_return(status: 200, body: fixture_file('workforce/workday/workforce_units_report.json', dir: 'ee'))
        end

        it 'succeeds with the saved secrets when the form leaves them blank', :aggregate_failures do
          put test_path, params: { integration: { client_secret: '', refresh_token: '' } }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response).to eq({})
        end

        it 'reports the failure of the values of the form without saving them', :aggregate_failures do
          stub_request(:post, integration.token_url).with(basic_auth: %w[workday-client-id typed-secret])
            .to_return(status: 401)

          put test_path, params: { integration: { client_secret: 'typed-secret' } }

          expect(json_response).to include(
            'error' => true,
            'service_response' => 'Workday rejected the client ID, client secret, or refresh token.'
          )
          expect(integration.reload.client_secret).to eq('workday-client-secret')
        end
      end

      it 'does not return the secrets in the form' do
        get edit_admin_application_settings_integration_path('workday')

        expect(response.body).not_to include('workday-client-secret', 'workday-refresh-token')
      end
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(workday_integration: false)
      end

      it_behaves_like 'hidden Workday integration'
    end

    context 'when the feature flag is enabled for another organization' do
      before do
        stub_feature_flags(workday_integration: create(:organization))
      end

      it_behaves_like 'hidden Workday integration'
    end

    context 'when the licensed feature is not available' do
      before do
        stub_licensed_features(workforce_hierarchies: false)
      end

      it_behaves_like 'hidden Workday integration'
    end

    context 'when the tenant is the top-level group', :saas_workday_group_integration do
      it_behaves_like 'hidden Workday integration'
    end
  end
end
