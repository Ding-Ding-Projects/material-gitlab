# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RequestAwareEntity, feature_category: :code_review_workflow do
  subject(:entity) do
    Class.new.include(described_class).new
  end

  it 'includes URL helpers' do
    expect(entity).to respond_to(:namespace_project_path)
  end

  it 'fetches request from options' do
    expect(entity).to receive(:options)
      .and_return({ request: 'some value' })

    expect(entity.request).to eq 'some value'
  end
end
