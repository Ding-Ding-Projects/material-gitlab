# frozen_string_literal: true

# This controller implements /.well-known paths that have no better home.
#
# Other controllers also implement /.well-known/* paths. They can be
# discovered by running `rails routes | grep "well-known"`.
class WellKnownController < ApplicationController # rubocop:disable Gitlab/NamespacedClass -- No relevant product domain exists
  skip_before_action :authenticate_user!, :check_two_factor_requirement
  feature_category :compliance_management, [:security_txt]
  feature_category :mobile, [:apple_app_site_association]

  def security_txt
    content = Gitlab::CurrentSettings.current_application_settings.security_txt_content
    if content.present?
      render plain: content
    else
      route_not_found
    end
  end

  def apple_app_site_association
    association = Gitlab::MobileApp::AppleAppSiteAssociation.new

    # iOS fetches this file signed out and follows no redirect, so answer a plain 404:
    # `route_not_found` would send the request to the sign-in page.
    return head :not_found unless Feature.enabled?(:mobile_app_universal_links, :instance) && association.available?

    expires_in 1.hour, public: true
    render json: association.to_h
  end
end
