# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Oauth::DeviceAuthorizationsController, feature_category: :system_access do
  describe 'organization maintenance mode enforcement', :without_current_organization do
    let_it_be_with_reload(:organization) { create(:organization) }
    let_it_be(:user, freeze: false) { create(:user, organization: organization) }

    before do
      sign_in(user)
    end

    subject(:request) { get '/oauth/device' }

    it_behaves_like 'a controller request enforcing organization maintenance mode'
  end
end
