# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe SystemCheck::App::DatabaseConfigExistsCheck, feature_category: :database do
  subject(:system_check) { described_class.new }

  describe '#check?' do
    subject { system_check.check? }

    context 'when config/database.yml exists' do
      before do
        allow(File).to receive(:exist?).with(Rails.root.join('config/database.yml')).and_return(true)
      end

      it { is_expected.to be(true) }
    end

    context 'when config/database.yml does not exist' do
      before do
        allow(File).to receive(:exist?).with(Rails.root.join('config/database.yml')).and_return(false)
      end

      it { is_expected.to be(false) }
    end
  end
end
