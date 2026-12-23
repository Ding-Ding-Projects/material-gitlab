# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sidebars::UncategorizedMenu, feature_category: :navigation do
  subject(:menu) { described_class.new({}) }

  it 'has title and sprite_icon' do
    expect(menu.title).to eq(_("Uncategorized"))
    expect(menu.sprite_icon).to eq("question")
  end
end
