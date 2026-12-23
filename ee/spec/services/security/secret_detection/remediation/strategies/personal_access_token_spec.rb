# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::SecretDetection::Remediation::Strategies::PersonalAccessToken, feature_category: :secret_detection do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:personal_access_token) { create(:personal_access_token, user: user) }
  let(:strategy) { described_class.new(project, user) }

  before_all do
    project.add_owner(user)
  end

  describe '#resolve' do
    let(:finding) do
      create(:vulnerabilities_finding, :with_secret_detection_pat, project: project,
        token_value: personal_access_token.token)
    end

    it 'returns the personal access token the finding leaked' do
      expect(strategy.resolve(finding)).to eq(personal_access_token)
    end

    it 'returns nil without a finding' do
      expect(strategy.resolve(nil)).to be_nil
    end

    context 'when the finding has no token value' do
      before do
        allow(finding).to receive(:token_value).and_return(nil)
      end

      it 'does not look anything up', :aggregate_failures do
        expect(Security::SecretDetection::TokenLookupService).not_to receive(:new)
        expect(strategy.resolve(finding)).to be_nil
      end
    end

    context 'when the token value matches no personal access token' do
      before do
        allow(finding).to receive(:token_value).and_return('glpat-unknown')
      end

      it 'returns nil' do
        expect(strategy.resolve(finding)).to be_nil
      end
    end
  end

  describe '#precheck' do
    subject(:result) { strategy.precheck(personal_access_token) }

    it 'returns nil when the token can be rotated' do
      expect(result).to be_nil
    end

    context 'when the secrets_manager_pat_rotation feature flag is disabled' do
      before do
        stub_feature_flags(secrets_manager_pat_rotation: false)
      end

      it 'returns a feature_disabled error' do
        expect(result).to be_error.and(have_attributes(reason: :feature_disabled))
      end
    end

    context 'when the feature flag is enabled only for another top-level namespace' do
      before do
        stub_feature_flags(secrets_manager_pat_rotation: create(:group))
      end

      it 'returns a feature_disabled error' do
        expect(result.reason).to eq(:feature_disabled)
      end
    end

    context "when the feature flag is enabled for the project's top-level namespace" do
      before do
        stub_feature_flags(secrets_manager_pat_rotation: project.root_ancestor)
      end

      it 'passes' do
        expect(result).to be_nil
      end
    end

    context 'when the project is in a subgroup' do
      let_it_be(:top_level_group) { create(:group) }
      let_it_be(:subgroup) { create(:group, parent: top_level_group) }
      let_it_be_with_reload(:project) { create(:project, group: subgroup) }

      before_all do
        project.add_owner(user)
      end

      context 'when the feature flag is enabled for the top-level group' do
        before do
          stub_feature_flags(secrets_manager_pat_rotation: top_level_group)
        end

        it 'passes' do
          expect(result).to be_nil
        end
      end

      context 'when the feature flag is enabled only for the subgroup' do
        before do
          stub_feature_flags(secrets_manager_pat_rotation: subgroup)
        end

        it 'returns a feature_disabled error' do
          expect(result.reason).to eq(:feature_disabled)
        end
      end
    end

    context 'when the personal access token no longer exists' do
      before do
        personal_access_token
        PersonalAccessToken.where(id: personal_access_token.id).delete_all
      end

      it 'returns a token_not_found error' do
        expect(result.reason).to eq(:token_not_found)
      end
    end

    context 'when the user may not rotate the token' do
      let_it_be(:personal_access_token) { create(:personal_access_token, user: create(:user)) }

      it 'returns a forbidden error' do
        expect(result.reason).to eq(:forbidden)
      end
    end

    context 'when the personal access token is already revoked' do
      let(:personal_access_token) { create(:personal_access_token, :revoked, user: user) }

      it 'returns a token_revoked error' do
        expect(result.reason).to eq(:token_revoked)
        expect(result.message).to eq('Token already revoked')
      end
    end

    context 'when the personal access token has expired' do
      let(:personal_access_token) { create(:personal_access_token, :expired, user: user) }

      it 'returns a token_expired error' do
        expect(result.reason).to eq(:token_expired)
      end
    end

    describe "rotating another user's token" do
      using RSpec::Parameterized::TableSyntax

      let_it_be(:admin) { create(:admin, owner_of: project) }
      let_it_be(:developer) { create(:user, developer_of: project) }
      let_it_be(:project_bot) { create(:user, :project_bot, maintainer_of: project) }

      let(:strategy) { described_class.new(project, public_send(actor)) }
      let(:personal_access_token) { create(:personal_access_token, user: public_send(token_owner)) }

      context 'when admin mode is enabled', :enable_admin_mode do
        where(:actor, :token_owner) do
          :admin | :developer
          :admin | :project_bot
        end

        with_them do
          it 'passes' do
            expect(result).to be_nil
          end
        end
      end

      context 'when admin mode is disabled' do
        # An owner can't rotate a project access token's bot either; remediation for bots is undecided.
        where(:actor, :token_owner) do
          :admin | :developer
          :user  | :developer
          :user  | :project_bot
        end

        with_them do
          it 'returns a forbidden error' do
            expect(result.reason).to eq(:forbidden)
          end
        end
      end
    end
  end

  describe '#rotate' do
    subject(:result) { strategy.rotate(personal_access_token) }

    let(:replacement) { result.payload[:replacement] }

    it 'revokes the token and returns its replacement', :aggregate_failures do
      expect(result).to be_success
      expect(personal_access_token.reload).to be_revoked
      expect(replacement.previous_personal_access_token_id).to eq(personal_access_token.id)
      expect(replacement).to be_active
    end

    it 'preserves the original token lifetime' do
      expect(replacement.expires_at).to eq(personal_access_token.expires_at)
    end

    context 'when the token is fine-grained' do
      let(:personal_access_token) do
        create(:granular_pat, user: user, boundary: Authz::Boundary.for(project), permissions: :create_work_item)
      end

      def scope_attributes(token)
        token.granular_scopes.map { |scope| [scope.access, scope.namespace_id, scope.permissions.sort] }
      end

      it 'rotates the token with the same fine-grained permissions', :aggregate_failures do
        expect(result).to be_success
        expect(replacement).to be_granular
        expect(scope_attributes(replacement)).to match_array(scope_attributes(personal_access_token))
      end
    end

    context 'when fine-grained tokens are enforced' do
      before do
        allow(Gitlab::CurrentSettings).to receive(:granular_tokens_enforced?).and_return(true)
      end

      it 'refuses to rotate a legacy token and leaves it active', :aggregate_failures do
        expect(result).to be_error
        expect(result.message).to eq(
          'Rotation of legacy personal access tokens is disabled. Use a fine-grained token instead.'
        )
        expect(personal_access_token.reload).not_to be_revoked
      end

      context 'when the token is fine-grained' do
        let(:personal_access_token) do
          create(:granular_pat, user: user, boundary: Authz::Boundary.for(project), permissions: :create_work_item)
        end

        it 'rotates the token', :aggregate_failures do
          expect(result).to be_success
          expect(personal_access_token.reload).to be_revoked
        end
      end
    end

    context 'when the token is already revoked' do
      let(:personal_access_token) { create(:personal_access_token, :revoked, user: user) }

      it 'returns the rotation error' do
        expect(result).to be_error
        expect(result.message).to eq('Token already revoked')
      end
    end

    context 'when the rotation notification raises' do
      before do
        allow_next_instance_of(NotificationService) do |notification_service|
          allow(notification_service).to receive(:access_token_rotated).and_raise(RedisClient::CannotConnectError)
        end
      end

      it 'still returns the replacement and leaves it active', :aggregate_failures do
        expect(result).to be_success
        expect(personal_access_token.reload).to be_revoked
        expect(replacement).to be_active
      end
    end
  end

  describe 'replacement accessors' do
    let(:replacement) { create(:personal_access_token, user: user) }

    it 'exposes the token value and name' do
      expect(strategy.replacement_value(replacement)).to eq(replacement.token)
      expect(strategy.replacement_name(replacement)).to eq(replacement.name)
    end

    it 'identifies the replacement in log fields' do
      expect(strategy.replacement_log_fields(replacement)).to eq(personal_access_token_id: replacement.id)
    end
  end

  describe '#revoke' do
    let(:replacement) { create(:personal_access_token, user: user) }

    it 'revokes the replacement' do
      expect(strategy.revoke(replacement)).to be_success
      expect(replacement.reload).to be_revoked
    end

    context 'when the replacement cannot be revoked' do
      before do
        allow_next_instance_of(PersonalAccessTokens::RevokeService) do |revoke_service|
          allow(revoke_service).to receive(:execute).and_return(ServiceResponse.error(message: 'revoke failed'))
        end
      end

      it 'returns the error' do
        expect(strategy.revoke(replacement)).to be_error
      end
    end
  end

  describe '#telemetry_property' do
    it 'returns legacy for a legacy token' do
      expect(strategy.telemetry_property(personal_access_token)).to eq('legacy')
    end

    context 'when the token is fine-grained' do
      let(:personal_access_token) do
        create(:granular_pat, user: user, boundary: Authz::Boundary.for(project), permissions: :create_work_item)
      end

      it 'returns granular' do
        expect(strategy.telemetry_property(personal_access_token)).to eq('granular')
      end
    end
  end
end
