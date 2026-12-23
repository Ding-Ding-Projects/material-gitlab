# frozen_string_literal: true

module API
  module Admin
    class EncryptionKeyRotations < ::API::Base
      feature_category :cell
      urgency :low

      before do
        authenticate!
        # Like the Admin area, the endpoint doesn't reveal itself to other users
        not_found! unless current_user.can_admin_all_resources?
      end

      namespace 'admin' do
        resources 'encryption_key_rotations' do
          desc 'Get the status of the encryption key rotations' do
            detail 'This feature was introduced in GitLab 19.8.'
            success ::API::Entities::Cells::EncryptionKeyRotation
            failure [
              { code: 401, message: '401 Unauthorized' },
              { code: 403, message: '403 Forbidden' },
              { code: 404, message: '404 Not found' }
            ]
            is_array true
            tags %w[encryption_key_rotations]
          end
          route_setting :authorization, permissions: :read_encryption_key_rotation, boundary_type: :instance,
            assignable_when: [:admin]
          get do # rubocop:disable API/ListEndpointPagination -- one entry per key family
            present ::Cells::EncryptionKeyRotationsPresenter.new.key_families,
              with: ::API::Entities::Cells::EncryptionKeyRotation
          end
        end
      end
    end
  end
end
