# frozen_string_literal: true

module Security
  module SecretDetection
    module Remediation
      module Strategies
        class PersonalAccessToken < Base
          def resolve(finding)
            token_value = finding&.token_value
            return unless token_value

            TokenLookupService.new.find('gitlab_personal_access_token', [token_value])[token_value]
          end

          def precheck(credential)
            # Rotation revokes a live credential, so every caller is gated, not only the mutation.
            # The top-level namespace is the actor so one flag change can cover a whole group.
            if Feature.disabled?(:secrets_manager_pat_rotation, project.root_ancestor)
              return error(_('Feature disabled'), :feature_disabled)
            end

            token = ::PersonalAccessToken.find_by_id(credential.id)
            return error(_('Personal access token not found'), :token_not_found) unless token

            unless Ability.allowed?(current_user, :rotate_personal_access_token, token.user)
              return error(_('You are not allowed to rotate this personal access token'), :forbidden)
            end

            # RotateService refuses this too, but without a reason that callers and metrics can tell apart.
            return error(s_('AccessTokens|Token already revoked'), :token_revoked) if token.revoked?

            # Rotating an expired token would turn a dead key into a live one.
            return error(_('Personal access token has expired'), :token_expired) if token.expired?

            nil
          end

          def rotate(credential)
            response = ::PersonalAccessTokens::RotateService.new(
              current_user,
              credential,
              nil,
              { keep_token_lifetime: true, creation_source: ::PersonalAccessToken::CREATION_SOURCE_API }
            ).execute
            return response unless response.success?

            ServiceResponse.success(payload: { replacement: response.payload[:personal_access_token] })
          end

          def replacement_value(replacement)
            replacement.token
          end

          def replacement_name(replacement)
            replacement.name
          end

          def revoke(replacement)
            ::PersonalAccessTokens::RevokeService.new(current_user, token: replacement).execute
          end

          def telemetry_property(credential)
            credential.granular? ? 'granular' : 'legacy'
          end

          def replacement_log_fields(replacement)
            { personal_access_token_id: replacement.id }
          end
        end
      end
    end
  end
end
