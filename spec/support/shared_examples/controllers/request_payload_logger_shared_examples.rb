# frozen_string_literal: true

RSpec.shared_examples 'RequestPayloadLogger information appended' do
  it 'logs custom information in the payload' do
    expect(controller).to receive(:append_info_to_payload).and_wrap_original do |method, payload|
      method.call(payload)

      expect(payload[:remote_ip]).to be_present
      expect(payload[:username]).to eq(user.username)
      expect(payload[:user_id]).to be_present
      expect(payload[:user_is_bot]).to eq(user.bot?)
      expect(payload[:ua]).to be_present
    end

    subject
  end

  it_behaves_like 'RequestPayloadLogger token information absent'
end

RSpec.shared_examples 'RequestPayloadLogger token information appended' do
  it 'logs the authenticating token in the payload' do
    expect(controller).to receive(:append_info_to_payload).and_wrap_original do |method, payload|
      method.call(payload)

      expect(payload).to include(
        token_type: token.class.name,
        token_id: token.id,
        token_application_id: token.application_id,
        token_scopes: token.scopes.map(&:to_sym),
        token_granularity: token_granularity,
        token_has_mcp_scope: token_has_mcp_scope
      )
    end

    subject
  end

  context 'when the log_token_request_context feature flag is disabled' do
    before do
      stub_feature_flags(log_token_request_context: false)
    end

    it_behaves_like 'RequestPayloadLogger token information absent'
  end
end

RSpec.shared_examples 'RequestPayloadLogger token information absent' do
  it 'does not log token information in the payload' do
    expect(controller).to receive(:append_info_to_payload).and_wrap_original do |method, payload|
      method.call(payload)

      expect(payload.keys).not_to include(
        :token_type, :token_id, :token_application_id, :token_granularity, :token_scopes, :token_has_mcp_scope
      )
    end

    subject
  end
end
