# frozen_string_literal: true

# Expects the including context to define `create_token`, a request that sends
# `granular_scopes` to a token create endpoint, and `name`, the name of the token it asks for.
RSpec.shared_examples 'refuses a deprecated assignable permission on token create' do
  include_context 'with a deprecated assignable permission'

  context 'when the permission has a replacement' do
    let(:granular_scopes) { [{ access: 'user', permissions: %w[read_job view_job] }] }

    it 'creates no token and names the replacement', :aggregate_failures do
      expect { create_token }.not_to change { PersonalAccessToken.where(name: name).count }

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']).to eq("400 Bad request - #{deprecated_permission_message}")
    end
  end

  context 'when the permission is retired' do
    let(:granular_scopes) { [{ access: 'user', permissions: %w[read_job read_retired_job] }] }

    it 'creates no token and says it can no longer be assigned', :aggregate_failures do
      expect { create_token }.not_to change { PersonalAccessToken.where(name: name).count }

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']).to eq("400 Bad request - #{retired_permission_message}")
    end
  end
end
