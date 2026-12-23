# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::Ci::Pipeline do
  let_it_be(:user) { create(:user) }
  let_it_be(:pipeline) { create(:ci_pipeline, user: user) }
  let_it_be(:job) { create(:ci_build, name: "rspec", coverage: 30.212, pipeline: pipeline) }

  let(:entity) { described_class.new(pipeline) }

  subject(:entity_json) { entity.as_json }

  exposed_fields = %i[before_sha tag yaml_errors created_at updated_at started_at finished_at committed_at duration queued_duration]

  exposed_fields.each do |field|
    it "exposes pipeline #{field}" do
      expect(entity_json[field]).to eq(pipeline.public_send(field))
    end
  end

  it 'exposes pipeline archived state' do
    expect(pipeline).to receive(:archived?).and_return(true).once

    expect(entity_json[:archived]).to be true
  end

  it 'exposes pipeline unarchived state' do
    expect(pipeline).to receive(:archived?).and_return(false).once

    expect(entity_json[:archived]).to be false
  end

  it 'exposes pipeline user basic information' do
    expect(entity_json[:user].keys).to include(:avatar_url, :web_url)
  end

  it 'exposes pipeline detailed status' do
    expect(entity_json[:detailed_status].keys).to include(:icon, :favicon)
  end

  it 'exposes pipeline coverage as a string' do
    expect(entity_json[:coverage]).to eq '30.21'
  end
end
