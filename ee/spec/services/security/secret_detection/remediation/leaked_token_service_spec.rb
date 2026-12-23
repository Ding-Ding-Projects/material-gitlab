# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::SecretDetection::Remediation::LeakedTokenService, :gitlab_secrets_manager,
  feature_category: :secret_detection do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let(:personal_access_token) { create(:personal_access_token, user: user) }
  let(:token_value) { personal_access_token.token }
  let(:finding) do
    create(:vulnerabilities_finding, :with_secret_detection_pat, project: project, token_value: token_value)
  end

  let(:report_type) { :secret_detection }
  let(:vulnerability) do
    finding.vulnerability.tap { |v| v.update!(report_type: report_type) }
  end

  let(:service) { described_class.new(project, user) }

  subject(:result) do
    service.execute(vulnerability_id: vulnerability.id, name: 'ROTATED_SECRET',
      environment: '*', branch: '*', description: 'Rotated from a leaked token')
  end

  before_all do
    project.add_owner(user)
  end

  before do
    stub_licensed_features(native_secrets_management: true, security_dashboard: true)
  end

  describe '#execute' do
    context 'when the user cannot read the vulnerability' do
      before do
        stub_licensed_features(native_secrets_management: true, security_dashboard: false)
      end

      it 'returns a vulnerability_not_found error and does not rotate the token', :aggregate_failures do
        expect(result).to be_error
        expect(result.reason).to eq(:vulnerability_not_found)
        expect(personal_access_token.reload).not_to be_revoked
      end
    end

    context 'when the vulnerability does not exist' do
      it 'returns a vulnerability_not_found error' do
        vulnerability # ensure the finding/vuln exist but pass a bad id
        expect(
          service.execute(vulnerability_id: non_existing_record_id, name: 'ROTATED_SECRET',
            environment: '*', branch: '*')
        ).to be_error.and(have_attributes(reason: :vulnerability_not_found))
      end
    end

    context 'when the vulnerability is not secret_detection' do
      let(:report_type) { :sast }

      it 'returns a not_secret_detection error' do
        expect(result).to be_error
        expect(result.reason).to eq(:not_secret_detection)
      end
    end

    context 'when the vulnerability has no finding' do
      let(:vulnerability) { create(:vulnerability, project: project, report_type: :secret_detection) }

      it 'returns a token_not_resolved error' do
        expect(result).to be_error
        expect(result.reason).to eq(:token_not_resolved)
      end
    end

    context 'when the finding has no token value' do
      let(:token_value) { nil }

      it 'returns a token_not_resolved error' do
        expect(result).to be_error
        expect(result.reason).to eq(:token_not_resolved)
      end
    end

    context 'when the leaked token cannot be resolved to a personal access token' do
      let(:token_value) { 'glpat-thisisnotarealtoken00' }

      it 'returns a token_not_resolved error' do
        expect(result).to be_error
        expect(result.reason).to eq(:token_not_resolved)
      end
    end

    context 'when the secrets manager is active and the token resolves' do
      before do
        provision_project_secrets_manager(secrets_manager, user)
      end

      it 'rotates the leaked token and stores the new value as a project secret' do
        expect(result).to be_success

        secret = result.payload[:secret]
        expect(secret.name).to eq('ROTATED_SECRET')
        expect(secret.environment).to eq('*')
        expect(personal_access_token.reload).to be_revoked
      end

      context 'when validity checks are enabled' do
        before do
          project.security_setting.update!(validity_checks_enabled: true)
        end

        it 'refreshes the token status of the finding' do
          expect_next_instance_of(Security::SecretDetection::UpdateTokenStatusService) do |status_service|
            expect(status_service).to receive(:execute_for_vulnerability_finding).with(finding.id)
          end

          expect(result).to be_success
        end

        context 'when refreshing the token status fails' do
          let(:status_error) { StandardError.new('status refresh failed') }

          before do
            allow_next_instance_of(Security::SecretDetection::UpdateTokenStatusService) do |status_service|
              allow(status_service).to receive(:execute_for_vulnerability_finding).and_raise(status_error)
            end
          end

          it 'still succeeds and tracks the exception', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(status_error, vulnerability_finding_id: finding.id)

            expect(result).to be_success
            expect(personal_access_token.reload).to be_revoked
          end
        end
      end

      shared_examples 'skips the token status refresh and logs why' do
        it 'still succeeds, skips the refresh and logs why', :aggregate_failures do
          expect(Security::SecretDetection::UpdateTokenStatusService).not_to receive(:new)
          allow(Gitlab::AppLogger).to receive(:info)
          expect(Gitlab::AppLogger).to receive(:info).with(a_hash_including(
            Labkit::Fields::LOG_MESSAGE =>
              'Skipped token status refresh after rotating a leaked token: validity checks are disabled',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            vulnerability_finding_id: finding.id
          ))

          expect(result).to be_success
          expect(personal_access_token.reload).to be_revoked
        end
      end

      context 'when validity checks are disabled' do
        before do
          project.security_setting.update!(validity_checks_enabled: false)
        end

        it_behaves_like 'skips the token status refresh and logs why'
      end

      context 'when the project has no security setting' do
        before do
          project.security_setting.destroy!
          project.reload
        end

        it_behaves_like 'skips the token status refresh and logs why'
      end

      context 'when the leaked token is fine-grained' do
        let(:personal_access_token) do
          create(:granular_pat, user: user, boundary: Authz::Boundary.for(project), permissions: :create_work_item)
        end

        it 'resolves and rotates it', :aggregate_failures do
          expect(result).to be_success
          expect(personal_access_token.reload).to be_revoked
          expect(user.personal_access_tokens.find_by(previous_personal_access_token_id: personal_access_token.id))
            .to be_granular
        end
      end
    end

    describe 'internal event tracking' do
      let(:event) { 'rotate_leaked_token_from_vulnerability' }
      let(:identifiers) { { user: user, project: project, namespace: project.namespace } }

      context 'when the rotation succeeds' do
        before do
          provision_project_secrets_manager(secrets_manager, user)
        end

        it 'tracks a success with the token type' do
          expect { result }.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'success', property: 'legacy' })
        end

        context 'when the leaked token is fine-grained' do
          let(:personal_access_token) do
            create(:granular_pat, user: user, boundary: Authz::Boundary.for(project), permissions: :create_work_item)
          end

          it 'tracks the granular token type' do
            expect { result }.to trigger_internal_events(event)
              .with(**identifiers, additional_properties: { label: 'success', property: 'granular' })
          end
        end
      end

      context 'when the token cannot be resolved' do
        let(:token_value) { nil }

        it 'tracks the reason without a token type' do
          expect { result }.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'token_not_resolved' })
        end
      end

      context 'when the leaked token is already revoked' do
        before do
          personal_access_token.revoke!
        end

        it 'tracks the revoked reason with the token type' do
          expect { result }.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'token_revoked', property: 'legacy' })
        end
      end

      context 'when the secrets manager is not active' do
        it 'tracks the inactive reason' do
          expect { result }.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'secrets_manager_inactive', property: 'legacy' })
        end

        it 'does not reuse the token type on a subsequent call that cannot resolve a credential' do
          expect(result.reason).to eq(:secrets_manager_inactive)

          expect do
            service.execute(vulnerability_id: non_existing_record_id, name: 'ROTATED_SECRET')
          end.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'vulnerability_not_found' })
        end
      end

      context 'when a precheck fails without a reason' do
        before do
          allow_next_instance_of(Security::SecretDetection::Remediation::Strategies::PersonalAccessToken) do |strategy|
            allow(strategy).to receive(:precheck).and_return(ServiceResponse.error(message: 'failed'))
          end
        end

        it 'tracks a generic error' do
          expect { result }.to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'error', property: 'legacy' })
        end
      end

      context 'when the preflight raises' do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecrets::RemediationStorageService) do |storage|
            allow(storage).to receive(:preflight).and_raise(SecretsManagement::SecretsManagerClient::ConnectionError)
          end
        end

        it 'tracks the exception and re-raises' do
          expect { expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ConnectionError) }
            .to trigger_internal_events(event)
            .with(**identifiers, additional_properties: { label: 'exception', property: 'legacy' })
        end
      end
    end

    describe 'rotation lease' do
      before do
        provision_project_secrets_manager(secrets_manager, user)
      end

      context 'when another secret operation holds the project lock' do
        include ExclusiveLeaseHelpers

        before do
          stub_exclusive_lease_taken("project_secret_operation:project_#{project.id}")
        end

        it 'refuses before rotating and keeps the token', :aggregate_failures do
          expect(result).to be_error
          expect(result.message).to include('Another secret operation in progress')
          expect(personal_access_token.reload).not_to be_revoked
          expect(user.personal_access_tokens.where(previous_personal_access_token_id: personal_access_token.id))
            .to be_empty
        end
      end
    end

    describe 'storing the replacement' do
      let(:new_token) do
        user.personal_access_tokens.find_by(previous_personal_access_token_id: personal_access_token.id)
      end

      let(:stored_values) { [] }

      before do
        provision_project_secrets_manager(secrets_manager, user)
      end

      context 'when the rotation notification raises' do
        before do
          allow_next_instance_of(NotificationService) do |notification_service|
            allow(notification_service).to receive(:access_token_rotated).and_raise(RedisClient::CannotConnectError)
          end
        end

        it 'still stores the new value and leaves the new token active', :aggregate_failures do
          expect(result).to be_success
          expect(result.payload[:secret].name).to eq('ROTATED_SECRET')
          expect(personal_access_token.reload).to be_revoked
          expect(new_token).to be_active
        end
      end

      context 'when storing the rotated value fails' do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |create_service|
            allow(create_service).to receive(:execute_without_lease) do |value:, **|
              stored_values << value
              ServiceResponse.error(message: 'store failed')
            end
          end
        end

        it 'revokes the new token and returns a store_failed error', :aggregate_failures do
          expect(result).to be_error
          expect(result.reason).to eq(:store_failed)
          expect(result.message).to include('so it was revoked', 'store failed')
          expect(personal_access_token.reload).to be_revoked
          expect(new_token).to be_revoked
        end

        it 'logs the failure without the token value', :aggregate_failures do
          logs = []
          allow(Gitlab::AppJsonLogger).to receive(:warn) { |payload| logs << payload }

          result

          logged = logs.find { |payload| payload[:message].to_s.start_with?('Rotated personal access token') }
          expect(logged).to include(
            Labkit::Fields::CLASS_NAME => described_class.name,
            Labkit::Fields::GL_PROJECT_ID => project.id,
            personal_access_token_id: new_token.id,
            revoked: true
          )
          # A reloaded token has no cleartext, so check against the value the service tried to store.
          rotated_value = stored_values.sole
          expect(rotated_value).to start_with(::PersonalAccessToken.token_prefix)
          expect(logged.to_s).not_to include(rotated_value, personal_access_token.token)
        end

        it 'does not refresh the token status' do
          expect(Security::SecretDetection::UpdateTokenStatusService).not_to receive(:new)

          expect(result).to be_error
        end

        context 'when the new token cannot be revoked' do
          before do
            allow_next_instance_of(PersonalAccessTokens::RevokeService) do |revoke_service|
              allow(revoke_service).to receive(:execute).and_return(ServiceResponse.error(message: 'revoke failed'))
            end
          end

          it 'tells the user to revoke it manually and tracks the failure', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(StandardError), hash_including(:personal_access_token_id, project_id: project.id))

            expect(result.reason).to eq(:store_failed)
            expect(result.message).to include('could not be stored or revoked', new_token.name)
          end

          it 'logs that the new token is still active' do
            allow(Gitlab::ErrorTracking).to receive(:track_exception)
            allow(Gitlab::AppJsonLogger).to receive(:warn)

            result

            expect(Gitlab::AppJsonLogger).to have_received(:warn).with(hash_including(revoked: false))
          end
        end
      end

      context 'when storing the rotated value raises' do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |create_service|
            allow(create_service).to receive(:execute_without_lease) do |value:, **|
              stored_values << value
              raise SecretsManagement::SecretsManagerClient::ConnectionError, 'connection refused'
            end
          end
        end

        it 'revokes the new token and re-raises', :aggregate_failures do
          expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ConnectionError)

          expect(new_token).to be_revoked
        end

        it 'logs the failure without the exception message or a token value', :aggregate_failures do
          logs = []
          allow(Gitlab::AppJsonLogger).to receive(:warn) { |payload| logs << payload }

          expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ConnectionError)

          logged = logs.find { |payload| payload[:message].to_s.start_with?('Rotated personal access token') }
          expect(logged).to include(revoked: true, store_error_reason: :exception)
          expect(logged.to_s).not_to include('connection refused', stored_values.sole, personal_access_token.token)
        end

        context 'when revoking the new token also raises' do
          before do
            allow_next_instance_of(PersonalAccessTokens::RevokeService) do |revoke_service|
              allow(revoke_service).to receive(:execute).and_raise(ActiveRecord::StatementInvalid, 'revoke failed')
            end
          end

          it 'still logs the failure and re-raises the store error', :aggregate_failures do
            logs = []
            allow(Gitlab::AppJsonLogger).to receive(:warn) { |payload| logs << payload }
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(ActiveRecord::StatementInvalid), hash_including(project_id: project.id))

            expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ConnectionError)

            logged = logs.find { |payload| payload[:message].to_s.start_with?('Rotated personal access token') }
            expect(logged).to include(revoked: nil, store_error_reason: :exception)
          end
        end
      end
    end

    describe 'strategy selection' do
      let(:fake_strategy_class) do
        Class.new(Security::SecretDetection::Remediation::Strategies::Base) do
          def resolve(_finding)
            :fake_credential
          end

          def precheck(_credential)
            ServiceResponse.error(message: 'stopped by fake', reason: :fake_stop)
          end

          def telemetry_property(_credential)
            'fake'
          end
        end
      end

      context 'when a strategy resolves the finding' do
        before do
          stub_const('Security::SecretDetection::Remediation::Strategies::Fake', fake_strategy_class)
          allow(Security::SecretDetection::Remediation::Strategies).to receive(:all)
            .and_return([Security::SecretDetection::Remediation::Strategies::Fake])
        end

        it 'uses it for the remediation and its telemetry property', :aggregate_failures do
          expect { expect(result.reason).to eq(:fake_stop) }
            .to trigger_internal_events('rotate_leaked_token_from_vulnerability')
            .with(user: user, project: project, namespace: project.namespace,
              additional_properties: { label: 'fake_stop', property: 'fake' })
        end
      end

      context 'when no strategy resolves the finding' do
        before do
          allow(Security::SecretDetection::Remediation::Strategies).to receive(:all).and_return([])
        end

        it 'returns a token_not_resolved error' do
          expect(result.reason).to eq(:token_not_resolved)
        end
      end
    end

    context 'when the secrets manager is not active' do
      it 'does not refresh the token status' do
        expect(Security::SecretDetection::UpdateTokenStatusService).not_to receive(:new)

        expect(result).to be_error
      end

      it 'returns the preflight error without revoking the leaked token', :aggregate_failures do
        expect(result).to be_error.and(have_attributes(reason: :secrets_manager_inactive))
        expect(personal_access_token.reload).not_to be_revoked
      end
    end

    context 'when the rotation feature flag is disabled' do
      before do
        provision_project_secrets_manager(secrets_manager, user)
        stub_feature_flags(secrets_manager_pat_rotation: false)
      end

      it 'returns the precheck error without revoking the leaked token', :aggregate_failures do
        expect(result).to be_error.and(have_attributes(reason: :feature_disabled))
        expect(personal_access_token.reload).not_to be_revoked
      end
    end
  end
end
