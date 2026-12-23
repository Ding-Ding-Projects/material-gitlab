# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Sidebars::MenuItem, feature_category: :navigation do
  let(:title) { 'foo' }
  let(:html_options) { {} }
  let(:extra) { {} }
  let(:menu_item) { described_class.new(title: title, active_routes: {}, link: '', container_html_options: html_options, **extra) }

  it 'includes by default aria-label attribute set to the title' do
    expect(menu_item.container_html_options).to eq({ aria: { label: title } })
  end

  context 'when aria-label is overridde during initialization' do
    let(:html_options) { { aria: { label: 'bar' } } }

    it 'sets the aria-label to the new attribute' do
      expect(menu_item.container_html_options).to eq html_options
    end
  end

  describe "#serialize_for_super_sidebar" do
    let(:html_options) { { class: 'custom-class' } }
    let(:extra) { { avatar: '/avatar.png', entity_id: 123 } }

    subject(:serialized) { menu_item.serialize_for_super_sidebar }

    it 'includes custom CSS classes' do
      expect(serialized[:link_classes]).to be('custom-class')
    end

    it 'includes avatar data' do
      expect(serialized[:avatar]).to be('/avatar.png')
      expect(serialized[:entity_id]).to be(123)
    end

    context 'with pill data' do
      let(:extra) { { has_pill: true, pill_count: '5', pill_count_field: 'countField' } }

      it 'includes pill count data' do
        expect(serialized[:pill_count]).to eq('5')
        expect(serialized[:pill_count_field]).to eq('countField')
      end
    end

    context 'with Feature Library metadata' do
      let(:extra) do
        { description: 'A short description.', tier: :premium, library_icon: 'rocket' }
      end

      it 'includes the Feature Library keys', :aggregate_failures do
        expect(serialized[:description]).to eq('A short description.')
        expect(serialized[:tier]).to eq(:premium)
        expect(serialized[:library_icon]).to eq('rocket')
      end

      it 'does not populate the keys the current sidebar renders' do
        expect(serialized).not_to have_key(:subtitle)
        expect(serialized[:icon]).to be_nil
      end
    end

    context 'without Feature Library metadata' do
      it 'omits the Feature Library keys entirely' do
        expect(serialized).not_to have_key(:description)
        expect(serialized).not_to have_key(:tier)
        expect(serialized).not_to have_key(:library_icon)
      end
    end

    context 'with badge data' do
      let(:extra) { { badge: { label: 'New' } } }

      it 'includes the badge data' do
        expect(serialized[:badge]).to eq({ label: 'New' })
      end
    end

    context 'without badge data' do
      it 'omits the badge key entirely' do
        expect(serialized).not_to have_key(:badge)
      end
    end

    context 'with search keywords' do
      let(:extra) { { search_keywords: ['Former name'] } }

      it 'includes the search keywords' do
        expect(serialized[:search_keywords]).to eq(['Former name'])
      end
    end
  end

  describe '#render?' do
    subject(:menu_item) do
      described_class.new(
        title: 'Test Item',
        link: '/test',
        active_routes: []
      )
    end

    context 'when render is not set' do
      it { is_expected.to be_render }
    end

    context 'when render is explicitly set' do
      context 'when set to false' do
        before do
          menu_item.render = false
        end

        it { is_expected.not_to be_render }
      end

      context 'when set to true' do
        before do
          menu_item.render = true
        end

        it { is_expected.to be_render }
      end
    end
  end
end
