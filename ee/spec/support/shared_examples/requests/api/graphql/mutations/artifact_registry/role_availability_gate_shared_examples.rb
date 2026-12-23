# frozen_string_literal: true

RSpec.shared_examples 'an Artifact Central role availability-gated GraphQL endpoint' do |
  service_class:,
  flag_off_extensions: nil,
  denied_extensions: nil
|
  context 'when the artifact_registry_ui flag is off' do
    before do
      stub_feature_flags(artifact_registry_ui: false)
    end

    it 'returns a top-level error and does not call the service', :aggregate_failures do
      expect(service_class).not_to receive(:new)

      perform_request(current_user)

      expect(graphql_errors).to include(a_hash_including('message' => /don't have permission/))
      expect(graphql_errors.first['extensions']).to eq(flag_off_extensions)
    end
  end

  context 'when the user cannot read the organization registry' do
    let_it_be(:non_member) { create(:user) }

    it 'returns a top-level error and does not call the service', :aggregate_failures do
      expect(service_class).not_to receive(:new)

      perform_request(non_member)

      expect(graphql_errors).to include(a_hash_including('message' => /don't have permission/))
      expect(graphql_errors.first['extensions']).to eq(denied_extensions)
    end
  end
end
