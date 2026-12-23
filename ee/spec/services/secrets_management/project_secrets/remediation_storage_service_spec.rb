# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::ProjectSecrets::RemediationStorageService, :gitlab_secrets_manager,
  feature_category: :secrets_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let(:service) { described_class.new(project, user) }

  let(:name) { 'ROTATED_SECRET' }
  let(:environment) { 'production' }
  let(:branch) { 'main' }
  let(:description) { 'Rotated from a leaked token' }
  let(:attributes) { { name: name, environment: environment, branch: branch, description: description } }

  before_all do
    project.add_owner(user)
  end

  describe '#with_lease' do
    subject(:result) { service.with_lease { ServiceResponse.success } }

    it_behaves_like 'an operation requiring an exclusive project secret operation lease'

    it 'returns the result of the block' do
      expect(service.with_lease { :done }).to eq(:done)
    end
  end

  describe '#preflight' do
    subject(:result) { service.preflight(**attributes) }

    context 'when the secrets manager is not active' do
      before do
        secrets_manager
      end

      it 'returns an inactive error' do
        expect(result).to be_error
        expect(result.reason).to eq(:secrets_manager_inactive)
        expect(result.message).to eq('Secrets manager is not active')
      end
    end

    context 'when no secrets manager exists' do
      it 'returns an inactive error' do
        expect(result.reason).to eq(:secrets_manager_inactive)
      end
    end

    context 'when the active secrets manager stores an old root namespace' do
      before do
        provision_project_secrets_manager(secrets_manager, user)
      end

      include_context 'with an active secrets manager on an old root namespace'

      it 'returns an inactive error' do
        expect(result).to be_error
        expect(result.message).to eq('Secrets manager is not active')
      end
    end

    context 'when the secrets manager is active' do
      before do
        provision_project_secrets_manager(secrets_manager, user)
      end

      it 'returns nil' do
        expect(result).to be_nil
      end

      context 'when the user can read secrets but not create them' do
        let_it_be(:reporter) { create(:user, reporter_of: project) }

        let(:service) { described_class.new(project, reporter) }

        before do
          update_project_secrets_permission(
            user: user, project: project, actions: %w[read], principal: { id: reporter.id, type: 'User' }
          )
        end

        it 'returns a create_forbidden error' do
          expect(result.reason).to eq(:create_forbidden)
        end
      end

      context 'when the user can create secrets but not read their metadata' do
        let_it_be(:creator) { create(:user, reporter_of: project) }

        let(:service) { described_class.new(project, creator) }

        before do
          update_project_secrets_permission(
            user: user, project: project, actions: %w[create read_value], principal: { id: creator.id, type: 'User' }
          )
        end

        it 'returns nil' do
          expect(result).to be_nil
        end
      end

      context 'when the namespace is not entitled to write secrets' do
        before do
          stub_secrets_manager_entitlement(state: :blocked, blocked_reason: :trial_expired)
        end

        it 'returns an entitlement_blocked error' do
          expect(result.reason).to eq(:entitlement_blocked)
        end
      end

      context 'when the project is archived' do
        before do
          project.update!(archived: true)
        end

        it 'returns a namespace_inactive error' do
          expect(result.reason).to eq(:namespace_inactive)
        end
      end

      context 'when a secret with the same name already exists' do
        before do
          SecretsManagement::ProjectSecrets::CreateService.new(project, user).execute(
            name: name, value: 'existing-value', environment: environment, branch: branch
          )
        end

        it 'returns a secret_exists error' do
          expect(result.reason).to eq(:secret_exists)
        end
      end

      context 'when the project has reached its secrets limit' do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecretsCountService) do |count_service|
            allow(count_service).to receive(:secrets_limit_exceeded?).and_return(true)
          end
        end

        it 'returns a secrets_limit_exceeded error' do
          expect(result.reason).to eq(:secrets_limit_exceeded)
        end
      end

      context 'when the secret name is invalid' do
        let(:name) { 'invalid name!' }

        it 'returns a validation error' do
          expect(result.reason).to eq(:invalid_secret)
          expect(result.message).to include("Name can contain only letters, digits and '_'.")
        end
      end

      context 'when the description is over the OpenBao custom metadata value limit' do
        # 200 characters, the frontend limit, but 600 bytes
        let(:description) { '密' * 200 }

        it 'returns a validation error' do
          expect(result.message).to include('Description is too long (600 B). The maximum size is 512 B.')
        end
      end
    end
  end

  describe '#store' do
    subject(:result) { service.store(value: 'secret-value', **attributes) }

    before do
      provision_project_secrets_manager(secrets_manager, user)
    end

    it 'stores the value as a project secret without taking the lease', :aggregate_failures do
      expect(service).not_to receive(:with_exclusive_lease_for)

      expect(result).to be_success

      secret = result.payload[:secret]
      expect(secret.name).to eq(name)
      expect(secret.environment).to eq(environment)
      expect(secret.branch).to eq(branch)
    end
  end
end
