# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BlobViewer::ComposerJson, feature_category: :source_code_management do
  include FakeBlobHelpers

  let(:project) { build_stubbed(:project) }
  let(:data) do
    <<-SPEC.strip_heredoc
      {
        "name": "laravel/laravel",
        "homepage": "https://laravel.com/"
      }
    SPEC
  end

  let(:blob) { fake_blob(path: 'composer.json', data: data) }

  subject(:viewer) { described_class.new(blob) }

  describe '#package_name' do
    it 'returns the package name' do
      expect(viewer).to receive(:prepare!)

      expect(viewer.package_name).to eq('laravel/laravel')
    end
  end
end
