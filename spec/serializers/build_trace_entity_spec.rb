# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BuildTraceEntity do
  let(:build) { build_stubbed(:ci_build) }
  let(:request) { instance_double(ActionDispatch::Request) }

  let(:stream) do
    Gitlab::Ci::Trace::Stream.new do
      StringIO.new('the-trace')
    end
  end

  let(:build_trace) do
    Ci::BuildTrace.new(build: build, stream: stream, state: nil)
  end

  let(:entity) do
    described_class.new(build_trace, request: request)
  end

  subject(:json) { entity.as_json }

  it 'includes build attributes' do
    expect(json[:id]).to eq(build.id)
    expect(json[:status]).to eq(build.status)
    expect(json[:complete]).to eq(build.complete?)
  end

  it 'includes whether the trace is archived' do
    expect(json[:archived]).to be(false)
  end

  it 'includes trace metadata' do
    expect(json).to include(:state)
    expect(json).to include(:append)
    expect(json).to include(:truncated)
    expect(json).to include(:offset)
    expect(json).to include(:size)
    expect(json).to include(:total)
  end

  it 'includes the trace content in json' do
    expect(json[:lines]).to eq(
      [
        { offset: 0, content: [{ text: 'the-trace' }] }
      ])
  end
end
