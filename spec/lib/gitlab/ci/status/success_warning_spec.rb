# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::SuccessWarning, feature_category: :continuous_integration do
  let(:status) { instance_double(Gitlab::Ci::Status::Core) }

  subject(:success_warning) do
    described_class.new(status)
  end

  describe '#text' do
    it { expect(success_warning.text).to eq 'Warning' }
  end

  describe '#label' do
    it { expect(success_warning.label).to eq 'passed with warnings' }
  end

  describe '#status_tooltip' do
    it { expect(success_warning.status_tooltip).to eq 'passed with warnings' }
  end

  describe '#icon' do
    it { expect(success_warning.icon).to eq 'status_warning' }
  end

  describe '#group' do
    it { expect(success_warning.group).to eq 'success-with-warnings' }
  end

  describe '#name' do
    it { expect(success_warning.name).to eq 'SUCCESS_WITH_WARNINGS' }
  end

  describe '.matches?' do
    let(:matchable) { instance_double(Ci::Pipeline) }

    context 'when matchable subject is successful' do
      before do
        allow(matchable).to receive(:success?).and_return(true)
      end

      context 'when matchable subject has warnings' do
        before do
          allow(matchable).to receive(:has_warnings?).and_return(true)
        end

        it 'is a correct match' do
          expect(described_class.matches?(matchable, instance_double(User))).to be true
        end
      end

      context 'when matchable subject does not have warnings' do
        before do
          allow(matchable).to receive(:has_warnings?).and_return(false)
        end

        it 'does not match' do
          expect(described_class.matches?(matchable, instance_double(User))).to be false
        end
      end
    end

    context 'when matchable subject is not successful' do
      before do
        allow(matchable).to receive(:success?).and_return(false)
      end

      context 'when matchable subject has warnings' do
        before do
          allow(matchable).to receive(:has_warnings?).and_return(true)
        end

        it 'does not match' do
          expect(described_class.matches?(matchable, instance_double(User))).to be false
        end
      end

      context 'when matchable subject does not have warnings' do
        it 'does not match' do
          expect(described_class.matches?(matchable, instance_double(User))).to be false
        end
      end
    end
  end
end
