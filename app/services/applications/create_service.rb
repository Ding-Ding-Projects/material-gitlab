# frozen_string_literal: true

module Applications
  class CreateService
    InsideTransactionError = Class.new(StandardError)

    attr_reader :current_user, :request, :params

    # The DeclareService response, nil when params carried no granular_scopes
    attr_reader :declaration

    # Why the application was not created, nil when it was or when it is invalid
    attr_reader :error_reason

    # EE would override and use `request` arg
    def initialize(current_user, request, params, access_token: nil)
      @current_user = current_user
      @request = request
      @params = params.except(:ip_address, :granular_scopes)
      @granular_scope_inputs = params[:granular_scopes]
      @access_token = access_token
    end

    def execute
      @application = Authn::OauthApplication.new(params)

      unless params[:scopes].present? || granular_scope_inputs.present?
        @application.errors.add(:base, _("Scopes can't be blank"))

        return @application
      end

      return granular_token_error if granular_token_with_legacy_scopes?

      # A joined transaction would swallow the ActiveRecord::Rollback that undoes a refused set
      raise InsideTransactionError if granular_scope_inputs && ::ApplicationRecord.inside_transaction?

      save_application

      @application
    end

    private

    attr_reader :granular_scope_inputs, :access_token

    def save_application(retry_claim: true)
      # One transaction so that a refused scope set leaves no application behind
      Authn::OauthApplication.transaction do
        next unless @application.save
        next if granular_scope_inputs.nil?

        @declaration = declare_granular_scopes
        next unless @declaration.error?

        @application.errors.add(:base, @declaration.message)
        raise ActiveRecord::Rollback
      end
    rescue Cells::TransactionRecord::Error => e
      raise unless e.cause.is_a?(GRPC::BadStatus)

      Gitlab::ErrorTracking.track_exception(e, feature_category: :system_access)
      return unless retry_claim

      @application = Authn::OauthApplication.new(params)
      save_application(retry_claim: false)
    end

    # @note PrivilegeEscalationCheck only covers a declared set, so legacy scopes would widen the application
    #   past the token
    def granular_token_with_legacy_scopes?
      access_token.try(:granular?) &&
        (Array(params[:scopes]).join(' ').split - [::Gitlab::Auth::GRANULAR_SCOPE.to_s]).any?
    end

    def granular_token_error
      @error_reason = :forbidden
      @application.errors.add(:base,
        s_('OAuthApplication|A granular token cannot add legacy scopes to an application.'))
      @application
    end

    def declare_granular_scopes
      ::Authz::OauthApplicationGranularScopes::DeclareService.new(
        current_user: current_user, application: @application, inputs: granular_scope_inputs,
        access_token: access_token
      ).execute
    end
  end
end

Applications::CreateService.prepend_mod_with('Applications::CreateService')
