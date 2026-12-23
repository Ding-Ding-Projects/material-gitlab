# frozen_string_literal: true

require 'fast_spec_helper'
require 'grape_entity'

RSpec.describe ::API::Entities::Ci::JobRequest::Port, feature_category: :continuous_integration do
  let(:port) { double(number: 80, protocol: 'http', name: 'name') }
  let(:entity) { described_class.new(port) }

  subject(:entity_json) { entity.as_json }

  it 'returns the port number' do
    expect(entity_json[:number]).to eq 80
  end

  it 'returns if the port protocol' do
    expect(entity_json[:protocol]).to eq 'http'
  end

  it 'returns the port name' do
    expect(entity_json[:name]).to eq 'name'
  end
end
