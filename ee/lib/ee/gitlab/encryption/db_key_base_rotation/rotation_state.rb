# frozen_string_literal: true

module EE
  module Gitlab
    module Encryption
      module DbKeyBaseRotation
        module RotationState
          extend ::Gitlab::Utils::Override

          private

          override :audit_event
          def audit_event(name, message, target = rotation, **details)
            ::Gitlab::Audit::Auditor.audit(
              name: name,
              author: ::Gitlab::Audit::UnauthenticatedAuthor.new(name: '(System)'),
              scope: ::Gitlab::Audit::InstanceScope.new,
              target: target,
              target_details: "#{key_family} rotation #{rotation_id}",
              message: message,
              additional_details: { key_family: key_family.to_s, rotation_id: rotation_id, **details }
            )

            nil
          rescue StandardError => e
            ::Gitlab::ErrorTracking.track_exception(e, audit_operation: name, key_family: key_family.to_s,
              rotation_id: rotation_id)
            nil
          end
        end
      end
    end
  end
end
