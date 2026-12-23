# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project > Settings > Packages and registries > Dependency proxy for Packages', :js,
  feature_category: :package_registry do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, namespace: user.namespace) }

  before do
    stub_licensed_features(dependency_proxy_for_packages: true)
    stub_config(dependency_proxy: { enabled: true })
    sign_in(user)
  end

  it 'passes axe automated accessibility testing' do
    visit_page

    click_button 'Expand Package registry'

    within_testid('dependency-proxy-settings') do
      expect(page).to have_text 'Dependency Proxy'
    end

    expect(page).to be_axe_clean.within_testid('packages-and-registries-project-settings')
                                .skipping :'link-in-text-block'
  end

  private

  def visit_page
    visit project_settings_packages_and_registries_path(project)
  end
end
