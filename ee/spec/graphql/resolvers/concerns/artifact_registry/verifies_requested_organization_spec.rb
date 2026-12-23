# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::VerifiesRequestedOrganization, feature_category: :artifact_registry do
  let(:adapter_class) do
    base = Class.new do
      include ::Gitlab::Graphql::Authorize::AuthorizeResource

      attr_reader :context

      def initialize(context)
        @context = context
      end

      def ready?(**)
        true
      end
    end

    Class.new(base).include(described_class)
  end

  subject(:ready) { adapter_class.new(context).ready? }

  context 'when the context has no request' do
    let(:context) { { current_organization: build_stubbed(:organization) } }

    it { is_expected.to be(true) }
  end

  context 'when the header is set but there is no current organization' do
    let(:request) do
      instance_double(ActionDispatch::Request, headers: { ::Gitlab::Current::Organization::HTTP_HEADER => '1' })
    end

    let(:context) { { request: request, current_organization: nil } }

    it 'refuses the request' do
      expect { ready }.to raise_error(::Gitlab::Graphql::Errors::ResourceNotAvailable)
    end
  end
end
