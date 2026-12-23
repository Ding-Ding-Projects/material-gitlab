# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Lazy, feature_category: :api do
  def load(key)
    BatchLoader.for(key).batch do |keys, loader|
      keys.each { |x| loader.call(x, x * x) }
    end
  end

  let(:value) { double(x: 1) }

  describe '#force' do
    subject(:lazy) { described_class.new { value.x } }

    it 'can extract the value' do
      expect(lazy.force).to be 1
    end

    it 'can derive new lazy values' do
      expect(lazy.then { |x| x + 2 }.force).to be 3
    end

    it 'only evaluates once' do
      expect(value).to receive(:x).once

      first_result = lazy.force

      expect(lazy.force).to eq(first_result)
    end

    it 'deals with nested laziness' do
      expect(described_class.new { load(10) }.force).to eq(100)
      expect(described_class.new { described_class.new { 5 } }.force).to eq 5
    end
  end

  describe '.with_value' do
    let(:inner) { described_class.new { value.x } }

    subject(:lazy) { described_class.with_value(inner, &:to_s) }

    it 'defers the application of a block to a value' do
      expect(value).not_to receive(:x)

      expect(lazy).to be_an_instance_of(described_class)
    end

    it 'evaluates to the application of the block to the value' do
      expect(value).to receive(:x).once

      expect(lazy.force).to eq(inner.force.to_s)
    end
  end

  describe '.force' do
    context 'when given a plain value' do
      subject(:result) { described_class.force(1) }

      it 'unwraps the value' do
        expect(result).to be 1
      end
    end

    context 'when given a wrapped lazy value' do
      subject(:result) { described_class.force(described_class.new { 2 }) }

      it 'unwraps the value' do
        expect(result).to be 2
      end
    end

    context 'when the value is from a batchloader' do
      subject(:result) { described_class.force(load(3)) }

      it 'syncs the value' do
        expect(result).to be 9
      end
    end

    context 'when the value is a GraphQL lazy' do
      subject(:result) { described_class.force(GitlabSchema.after_lazy(load(3)) { |x| x + 1 }) }

      it 'forces the evaluation' do
        expect(result).to be 10
      end
    end

    context 'when the value is a promise' do
      subject(:result) { described_class.force(::Concurrent::Promise.new { 4 }) }

      it 'executes the promise and waits for the value' do
        expect(result).to be 4
      end
    end
  end
end
