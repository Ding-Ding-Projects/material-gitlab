# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sidebars::Projects::SuperSidebarMenus::OperationsMenu, feature_category: :navigation do
  subject(:menu) { described_class.new({}) }

  let(:items) { menu.instance_variable_get(:@items) }

  it 'has title and sprite_icon' do
    expect(menu.title).to eq(s_("Navigation|Operate"))
    expect(menu.sprite_icon).to eq("cloud-pod")
  end

  it 'defines list of NilMenuItem placeholders' do
    expect(items.map(&:class).uniq).to eq([Sidebars::NilMenuItem])
    expect(items.map(&:item_id)).to eq([
      :environments,
      :kubernetes,
      :terraform_states,
      :infrastructure_registry,
      :google_cloud,
      :aws
    ])
  end
end
