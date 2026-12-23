# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::MobilePush::WidgetReloadPayload, feature_category: :mobile do
  it 'collapses per user' do
    expect(described_class.new(build_stubbed(:user, id: 42)).collapse_id).to eq('widgets-42')
  end
end
