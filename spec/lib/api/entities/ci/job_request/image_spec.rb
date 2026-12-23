# frozen_string_literal: true

require 'fast_spec_helper'
require 'grape_entity'

RSpec.describe API::Entities::Ci::JobRequest::Image, feature_category: :continuous_integration do
  let(:ports) { [{ number: 80, protocol: 'http', name: 'name' }] }
  let(:image) do
    double(name: 'image_name', entrypoint: ['foo'], executor_opts: {}, ports: ports, pull_policy: ['if-not-present'])
  end

  let(:entity) { described_class.new(image) }

  subject(:json) { entity.as_json }

  it 'returns the image name' do
    expect(json[:name]).to eq 'image_name'
  end

  it 'returns the entrypoint' do
    expect(json[:entrypoint]).to eq ['foo']
  end

  it 'returns the ports' do
    expect(json[:ports]).to eq ports
  end

  context 'when the ports param is nil' do
    let(:ports) { nil }

    it 'does not return the ports' do
      expect(json[:ports]).to be_nil
    end
  end

  it 'returns the executor_opts options' do
    expect(json[:executor_opts]).to eq({})
  end

  it 'returns the pull policy' do
    expect(json[:pull_policy]).to eq(['if-not-present'])
  end
end
