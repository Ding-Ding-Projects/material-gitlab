# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe SystemCheck::App::SystemdUnitFilesOrInitScriptUpToDateCheck, feature_category: :tooling do
  subject(:system_check) { described_class.new }

  describe '#check?' do
    subject { system_check.check? }

    let(:recipe_path) { Rails.root.join('lib/support/init.d/gitlab') }
    let(:recipe_content) { 'recipe' }

    before do
      allow(system_check).to receive(:unit_files_exist?).and_return(false)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with(recipe_path).and_return(recipe_content)
    end

    context 'when the installed init script matches the recipe' do
      before do
        allow(File).to receive(:read).with(described_class::SCRIPT_PATH).and_return(recipe_content)
      end

      it { is_expected.to be(true) }
    end

    context 'when the installed init script differs from the recipe' do
      before do
        allow(File).to receive(:read).with(described_class::SCRIPT_PATH).and_return('outdated')
      end

      it { is_expected.to be(false) }
    end
  end
end
