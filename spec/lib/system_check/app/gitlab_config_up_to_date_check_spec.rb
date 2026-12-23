# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe SystemCheck::App::GitlabConfigUpToDateCheck, feature_category: :tooling do
  subject(:system_check) { described_class.new }

  describe '#skip?' do
    subject { system_check.skip? }

    context 'when config/gitlab.yml exists' do
      before do
        allow(File).to receive(:exist?).with(Rails.root.join('config/gitlab.yml')).and_return(true)
      end

      it { is_expected.to be(false) }
    end

    context 'when config/gitlab.yml does not exist' do
      before do
        allow(File).to receive(:exist?).with(Rails.root.join('config/gitlab.yml')).and_return(false)
      end

      it { is_expected.to be(true) }
    end
  end
end
