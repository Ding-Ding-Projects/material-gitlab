# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Admin::EncryptionKeyRotations, feature_category: :cell do
  let_it_be(:admin) { create(:admin) }

  let(:path) { '/admin/encryption_key_rotations' }
  let(:key_families) do
    [
      Cells::EncryptionKeyRotationsPresenter::KeyFamily.new(
        key_family: 'db_key_base', status: 'in_progress', rotation_id: '3f9a1c0d2b7e4a65',
        first_seen_at: Time.zone.parse('2026-12-01T10:00:00Z'), completed_at: nil,
        tables: [
          Cells::EncryptionKeyRotationsPresenter::Table.new(table_name: 'web_hooks', status: 'verification', pass: 1),
          Cells::EncryptionKeyRotationsPresenter::Table.new(table_name: 'integrations', status: 'done', pass: nil)
        ]
      )
    ]
  end

  before do
    allow_next_instance_of(Cells::EncryptionKeyRotationsPresenter) do |presenter|
      allow(presenter).to receive(:key_families).and_return(key_families)
    end
  end

  describe 'GET /admin/encryption_key_rotations' do
    it_behaves_like 'GET request permissions for admin mode' do
      let(:failed_status_code) { :not_found }
    end

    it_behaves_like 'authorizing granular token permissions', :read_encryption_key_rotation do
      let(:boundary_object) { :instance }
      let(:user) { admin }
      let(:request) do
        get api(path, personal_access_token: pat)
      end
    end

    it 'returns the status of each key family' do
      get api(path, admin, admin_mode: true)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to eq([{
        'key_family' => 'db_key_base',
        'status' => 'in_progress',
        'rotation_id' => '3f9a1c0d2b7e4a65',
        'first_seen_at' => '2026-12-01T10:00:00.000Z',
        'completed' => false,
        'completed_at' => nil,
        'tables' => [
          { 'table_name' => 'web_hooks', 'status' => 'verification', 'pass' => 1 },
          { 'table_name' => 'integrations', 'status' => 'done', 'pass' => nil }
        ]
      }])
    end

    it 'returns unauthorized without authentication' do
      get api(path)

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end
end
