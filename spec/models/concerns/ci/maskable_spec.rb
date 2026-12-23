# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Maskable, feature_category: :pipeline_composition do
  let(:variable) { build(:ci_variable) }

  describe 'masked value validations' do
    subject(:masked_var) { variable }

    context 'when variable is masked and expanded' do
      before do
        masked_var.masked = true
        masked_var.raw = false
      end

      it { is_expected.not_to allow_value('hello').for(:value) }
      it { is_expected.not_to allow_value('hello world').for(:value) }
      it { is_expected.not_to allow_value('hello$VARIABLEworld').for(:value) }
      it { is_expected.not_to allow_value('hello\rworld').for(:value) }
      it { is_expected.to allow_value('helloworld').for(:value) }
    end

    context 'when method :raw is not defined' do
      let(:test_var_class) do
        Struct.new(:masked?) do
          include ActiveModel::Validations
          include Ci::Maskable
        end
      end

      let(:variable) { test_var_class.new(true) }

      it 'evaluates masked variables as expanded' do
        expect(masked_var).not_to be_masked_and_raw
        expect(masked_var).to be_masked_and_expanded
      end
    end

    context 'when variable is masked and raw' do
      before do
        masked_var.masked = true
        masked_var.raw = true
      end

      it { is_expected.not_to allow_value('hello').for(:value) }
      it { is_expected.not_to allow_value('hello world').for(:value) }
      it { is_expected.to allow_value('hello\rworld').for(:value) }
      it { is_expected.to allow_value('hello$VARIABLEworld').for(:value) }
      it { is_expected.to allow_value('helloworld!!!').for(:value) }
      it { is_expected.to allow_value('hell******world').for(:value) }
      it { is_expected.to allow_value('helloworld123').for(:value) }
    end

    context 'when variable is not masked' do
      before do
        masked_var.masked = false
      end

      it { is_expected.to allow_value('hello').for(:value) }
      it { is_expected.to allow_value('hello world').for(:value) }
      it { is_expected.to allow_value('hello$VARIABLEworld').for(:value) }
      it { is_expected.to allow_value('hello\rworld').for(:value) }
      it { is_expected.to allow_value('helloworld').for(:value) }
    end
  end

  describe 'Regexes' do
    context 'with MASK_AND_RAW_REGEX' do
      subject(:regex) { Ci::Maskable::MASK_AND_RAW_REGEX }

      it 'does not match strings shorter than 8 letters' do
        expect(regex.match?('hello')).to be(false)
      end

      it 'does not match strings with spaces' do
        expect(regex.match?('hello world')).to be(false)
      end

      it 'does not match strings that span more than one line' do
        string = <<~TEXT
          hello
          world
        TEXT

        expect(regex.match?(string)).to be(false)
      end

      it 'matches valid strings' do
        expect(regex.match?('hello$VARIABLEworld')).to be(true)
        expect(regex.match?('Hello+World_123/@:-~.')).to be(true)
        expect(regex.match?('hello\rworld')).to be(true)
        expect(regex.match?('HelloWorld%#^')).to be(true)
      end
    end

    context 'with REGEX' do
      subject(:regex) { Ci::Maskable::REGEX }

      it 'does not match strings shorter than 8 letters' do
        expect(regex.match?('hello')).to be(false)
      end

      it 'does not match strings with spaces' do
        expect(regex.match?('hello world')).to be(false)
      end

      it 'does not match strings with shell variables' do
        expect(regex.match?('hello$VARIABLEworld')).to be(false)
      end

      it 'does not match strings with escape characters' do
        expect(regex.match?('hello\rworld')).to be(false)
      end

      it 'does not match strings that span more than one line' do
        string = <<~TEXT
          hello
          world
        TEXT

        expect(regex.match?(string)).to be(false)
      end

      it 'does not match strings using unsupported characters' do
        expect(regex.match?('HelloWorld%#^')).to be(false)
      end

      it 'matches valid strings' do
        expect(regex.match?('Hello+World_123/@:-~.')).to be(true)
      end
    end
  end

  describe '#to_hash_variable' do
    subject(:hash_variable) { variable.to_hash_variable }

    it 'exposes the masked attribute' do
      expect(hash_variable).to include(:masked)
    end
  end
end
