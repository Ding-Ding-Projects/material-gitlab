# frozen_string_literal: true

module Authn
  module OauthApplications
    # Re-fetches the Client ID Metadata Document of a CIMD application once its cached
    # copy expires, and updates the application's name and redirect URIs to match.
    class RefreshFromClientMetadataDocumentService
      include Gitlab::Loggable

      # Section 6.2 of draft-03 asks for a default when the response gives no cache duration,
      # and lets us fetch less often than its headers ask, which covers the floor. Fetching
      # again before max-age runs out, as the cap does, is always allowed.
      MIN_CACHE_DURATION = 5.minutes
      MAX_CACHE_DURATION = 24.hours
      DEFAULT_CACHE_DURATION = 1.hour
      # A failed fetch rejects a client whose document last confirmed it this long ago, as if retired.
      # This is time since the last confirmation, not how long the document has been down.
      UNCONFIRMED_LIMIT = 7.days
      LOGGED_REDIRECT_URIS = 10
      LOGGED_REDIRECT_URI_LENGTH = 100

      def self.record_fetch(application, max_age)
        Rails.cache.write(cache_key(application), true, expires_in: cache_duration(max_age))
      end

      def self.cache_key(application)
        "oauth_applications:cimd_document_fetched:#{application.id}"
      end

      def self.cache_duration(max_age)
        return DEFAULT_CACHE_DURATION if max_age.nil?

        max_age.seconds.clamp(MIN_CACHE_DURATION, MAX_CACHE_DURATION)
      end

      def initialize(application, current_user:, request:)
        @application = application
        @current_user = current_user
        @request = request
      end

      def execute
        cached = Rails.cache.read(cache_key)
        return invalid_document(cached) if cached.is_a?(String)
        return success if cached

        # A throttled user keeps the stored metadata, unless it is past the unconfirmed limit, and leaves the
        # claim for the next request.
        throttled_key = throttled_rate_limit_key
        return throttled(throttled_key) if throttled_key

        # A request that wins this claim fetches; the rest use the stored metadata meanwhile.
        return success unless Rails.cache.write(cache_key, true, expires_in: MIN_CACHE_DURATION, unless_exist: true)

        result = FetchClientMetadataDocumentService.new(application.cimd_url).execute
        # A transient failure keeps the stored metadata, as the draft asks. The claim retries it later.
        return fetch_failed if result.reason == :fetch_failed
        return reject(result.message) if result.error?

        update_application(result.payload)
      end

      private

      attr_reader :application, :current_user, :request

      def cache_key
        self.class.cache_key(application)
      end

      # @note A refresh fetch counts against the same limits as creating a client.
      def throttled_rate_limit_key
        CreateFromClientMetadataDocumentService.throttled_rate_limit_key(request: request, user: current_user)
      end

      # @note A throttled request cannot confirm the client, so one past the unconfirmed limit is not let through.
      #   The error is not cached, so it does not reject the client for other users.
      def throttled(key)
        return success if application.updated_at > UNCONFIRMED_LIMIT.ago

        ServiceResponse.error(
          message: _('Too many requests. Try again later.'),
          reason: :rate_limited,
          payload: { retry_after: ::Gitlab::ApplicationRateLimiter.period_for(key).to_i }
        )
      end

      def update_application(document)
        application.assign_client_metadata(**document.slice(:client_name, :redirect_uris))
        changes = application.changes

        if changes.any?
          unless application.save
            return reject(
              "Client ID Metadata Document is not valid: #{application.errors.full_messages.to_sentence}"
            )
          end

          log_updated(changes)
        else
          # updated_at doubles as the time the document last confirmed this metadata. Saving a CIMD
          # application any other way (admin edit, data migration) also restarts the 7-day unconfirmed count.
          application.touch
        end

        self.class.record_fetch(application, document[:max_age])
        success
      end

      # @note Section 6.2 of draft-03 lets us avoid repeatedly fetching a URL even when its headers
      #   ask for more, so this caches the rejection to keep every connection from re-fetching a
      #   broken client.
      def reject(message)
        Rails.cache.write(cache_key, message, expires_in: MIN_CACHE_DURATION)
        log_rejected(message)
        invalid_document(message)
      end

      # @note The rejection blocks every user of the client until it expires, so log why.
      def log_rejected(message)
        Gitlab::AppLogger.warn(build_structured_payload_labkit(
          message: 'Could not update OAuth application from Client ID Metadata Document',
          :cimd_url => application.cimd_url, :application_id => application.id,
          Labkit::Fields::ERROR_TYPE => :invalid_document, Labkit::Fields::ERROR_MESSAGE => message,
          Labkit::Fields::GL_ORGANIZATION_ID => application.organization_id,
          Labkit::Fields::GL_USER_ID => current_user.id
        ))
      end

      # @note The application has no owner, so this log is the only record of the change. It logs
      #   which redirect URIs were added or removed, capped, because the full lists can reach 400 KB.
      def log_updated(changes)
        old_name, new_name = changes['name']
        old_uris, new_uris = changes.fetch('redirect_uri', [nil, nil]).map { |uris| uris.to_s.split("\n") }

        Gitlab::AppLogger.info(build_structured_payload_labkit(
          message: 'Updated OAuth application from Client ID Metadata Document',
          :cimd_url => application.cimd_url, :application_id => application.id,
          :changed_attributes => changes.keys, :old_name => old_name, :new_name => new_name,
          :added_redirect_uris => loggable(new_uris - old_uris),
          :removed_redirect_uris => loggable(old_uris - new_uris),
          Labkit::Fields::GL_ORGANIZATION_ID => application.organization_id,
          Labkit::Fields::GL_USER_ID => current_user.id
        ).compact)

        nil
      end

      def loggable(uris)
        uris.first(LOGGED_REDIRECT_URIS).map { |uri| uri.truncate(LOGGED_REDIRECT_URI_LENGTH) }.presence
      end

      def fetch_failed
        return success if application.updated_at > UNCONFIRMED_LIMIT.ago

        days = UNCONFIRMED_LIMIT.in_days.to_i
        reject("Client ID Metadata Document could not be fetched and has not confirmed this client in #{days} days")
      end

      def invalid_document(message)
        ServiceResponse.error(message: message, reason: :invalid_document)
      end

      def success
        ServiceResponse.success(payload: { application: application })
      end
    end
  end
end
