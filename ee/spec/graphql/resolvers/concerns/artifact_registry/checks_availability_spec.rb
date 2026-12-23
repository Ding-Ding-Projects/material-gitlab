# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::ChecksAvailability, feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:other_organization) { create(:organization) }
  let_it_be(:member) { create(:user, organization: organization) }
  let_it_be(:non_member) { create(:user) }

  let(:adapter_class) do
    Class.new do
      include ::Gitlab::Graphql::Authorize::AuthorizeResource
      include ::ArtifactRegistry::ChecksAvailability

      def initialize(user, organization)
        @current_user = user
        @organization = organization
      end

      def enabled?
        artifact_registry_enabled?
      end

      def ensure_available!(**kwargs)
        ensure_artifact_registry_available!(**kwargs)
      end

      private

      attr_reader :current_user

      def artifact_registry_organization
        @organization
      end
    end
  end

  let(:user) { member }
  let(:target_organization) { organization }

  subject(:adapter) { adapter_class.new(user, target_organization) }

  describe '#artifact_registry_enabled?' do
    context 'when the artifact_registry_ui flag is enabled' do
      it { expect(adapter.enabled?).to be(true) }
    end

    context 'when the artifact_registry_ui flag is disabled' do
      before do
        stub_feature_flags(artifact_registry_ui: false)
      end

      it { expect(adapter.enabled?).to be(false) }
    end

    context 'when the flag is enabled for a different organization only' do
      before do
        stub_feature_flags(artifact_registry_ui: other_organization)
      end

      it 'scopes the flag to each organization', :aggregate_failures do
        expect(adapter.enabled?).to be(false)
        expect(adapter_class.new(user, other_organization).enabled?).to be(true)
      end

      context 'when the organization is nil' do
        let(:target_organization) { nil }

        it { expect(adapter.enabled?).to be(false) }
      end
    end
  end

  describe '#ensure_artifact_registry_available!' do
    context 'when the flag is on and the user can read Artifact Central' do
      it 'does not raise' do
        expect { adapter.ensure_available! }.not_to raise_error
      end
    end

    context 'when the artifact_registry_ui flag is disabled' do
      before do
        stub_feature_flags(artifact_registry_ui: false)
      end

      it 'raises ResourceNotAvailable' do
        expect { adapter.ensure_available! }
          .to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable)
      end

      it 'forwards disabled_extensions when provided' do
        args = { disabled_extensions: { code: 'unavailable' }, extensions: { code: 'denied' } }

        expect { adapter.ensure_available!(**args) }
          .to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable) do |error|
            expect(error.extensions).to eq(code: 'unavailable')
          end
      end
    end

    context 'when the user lacks :read_artifact_central on the organization' do
      let(:user) { non_member }

      it 'raises ResourceNotAvailable' do
        expect { adapter.ensure_available! }
          .to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable)
      end

      it 'forwards extensions when provided' do
        args = { disabled_extensions: { code: 'unavailable' }, extensions: { code: 'denied' } }

        expect { adapter.ensure_available!(**args) }
          .to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable) do |error|
            expect(error.extensions).to eq(code: 'denied')
          end
      end
    end

    context 'when the organization is nil' do
      let(:target_organization) { nil }

      it 'raises ResourceNotAvailable' do
        expect { adapter.ensure_available! }
          .to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable)
      end
    end
  end

  describe '#artifact_registry_organization' do
    it 'raises Gitlab::AbstractMethodError when not implemented' do
      incomplete_class = Class.new { include ::ArtifactRegistry::ChecksAvailability }

      expect { incomplete_class.new.send(:artifact_registry_organization) }
        .to raise_error(Gitlab::AbstractMethodError)
    end
  end
end
