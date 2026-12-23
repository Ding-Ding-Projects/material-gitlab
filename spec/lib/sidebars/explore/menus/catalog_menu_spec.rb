# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sidebars::Explore::Menus::CatalogMenu, feature_category: :navigation do
  let_it_be(:current_user) { build(:user) }
  let_it_be(:user) { build(:user) }

  let(:context) { Sidebars::Context.new(current_user: current_user, container: user) }

  subject(:menu) { described_class.new(context) }

  it 'renders' do
    expect(menu.render?).to be(true)
  end

  it 'renders the correct link' do
    expect(menu.link).to match "explore/catalog"
  end

  it 'renders the correct title' do
    expect(menu.title).to eq "CI/CD Catalog"
  end

  it 'renders the correct icon' do
    expect(menu.sprite_icon).to eq "catalog-checkmark"
  end
end
