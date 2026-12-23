# frozen_string_literal: true

module ArtifactRegistry
  # When the URL names an organization, Gitlab::Current::Organization ignores the
  # X-GitLab-Organization-ID header. Refuse a header that disagrees, so a request
  # can't act in an organization the client didn't ask for.
  module VerifiesRequestedOrganization
    def ready?(**args)
      verify_requested_organization!

      super
    end

    private

    def verify_requested_organization!
      raise_resource_not_available_error! if requested_organization_mismatch?
    end

    def requested_organization_mismatch?
      header = requested_organization_header
      return false if header.blank?

      # Parse like Gitlab::Current::Organization#from_headers, so `05` matches organization 5.
      header.to_i != context[:current_organization]&.id
    end

    def requested_organization_header
      request = context[:request]
      return unless request

      request.headers[::Gitlab::Current::Organization::HTTP_HEADER]
    end
  end
end
