# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Group::Common, feature_category: :continuous_integration do
  subject(:status) do
    Gitlab::Ci::Status::Core.new(double, double)
      .extend(described_class)
  end

  it 'does not have action' do
    expect(status).not_to have_action
  end

  it 'does not have details' do
    expect(status).not_to have_details
  end

  it 'has no details_path' do
    expect(status.details_path).to be_falsy
  end
end
