# frozen_string_literal: true

get '/.well-known/change-password', to: redirect('-/user_settings/password/edit'), status: 302
get '/.well-known/security.txt', to: 'well_known#security_txt'

# iOS reads this file from the root of the domain only, so the
# `/o/:organization_path` scope gets no copy of it.
unless @organization_scoped_routes
  get '/.well-known/apple-app-site-association',
    to: 'well_known#apple_app_site_association',
    format: false,
    defaults: { format: :json }
end
