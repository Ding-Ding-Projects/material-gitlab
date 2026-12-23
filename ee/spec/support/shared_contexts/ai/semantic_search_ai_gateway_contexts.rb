# frozen_string_literal: true

RSpec.shared_context 'for semantic search on SaaS' do
  before do
    stub_saas_features(gitlab_com_subscriptions: true)
    allow(::Gitlab::AiGateway).to receive_messages(
      self_hosted_enabled_for_dedicated?: true,
      has_self_hosted_ai_gateway?: false
    )
  end
end

RSpec.shared_context 'for semantic search on Dedicated, Duo Self-Hosted off' do
  before do
    stub_saas_features(gitlab_com_subscriptions: false)
    allow(::Gitlab::AiGateway).to receive_messages(
      self_hosted_enabled_for_dedicated?: false,
      has_self_hosted_ai_gateway?: false
    )
  end
end

RSpec.shared_context 'for semantic search on Dedicated, Duo Self-Hosted off, self-hosted url set' do
  before do
    stub_saas_features(gitlab_com_subscriptions: false)
    allow(::Gitlab::AiGateway).to receive_messages(
      self_hosted_enabled_for_dedicated?: false,
      has_self_hosted_ai_gateway?: true
    )
  end
end

RSpec.shared_context 'for semantic search on Dedicated, Duo Self-Hosted on, no self-hosted url' do
  before do
    stub_saas_features(gitlab_com_subscriptions: false)
    allow(::Gitlab::AiGateway).to receive_messages(
      self_hosted_enabled_for_dedicated?: true,
      has_self_hosted_ai_gateway?: false
    )
  end
end

RSpec.shared_context 'for semantic search, Duo Self-Hosted on, self-hosted url set' do
  before do
    stub_saas_features(gitlab_com_subscriptions: false)
    allow(::Gitlab::AiGateway).to receive_messages(
      self_hosted_enabled_for_dedicated?: true,
      has_self_hosted_ai_gateway?: true
    )
  end
end
