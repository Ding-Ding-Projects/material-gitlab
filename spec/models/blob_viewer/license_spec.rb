# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BlobViewer::License do
  include FakeBlobHelpers

  let(:project) { create(:project, :repository) }
  let(:blob) { fake_blob(path: 'LICENSE') }

  subject(:viewer) { described_class.new(blob) }

  describe '#license' do
    it 'returns the blob project repository license' do
      expect(viewer.license).not_to be_nil
      expect(viewer.license).to eq(project.repository.license)
    end
  end

  describe '#render_error' do
    context 'when there is no license' do
      before do
        allow(project.repository).to receive(:license).and_return(nil)
      end

      it 'returns :unknown_license' do
        expect(viewer.render_error).to eq(:unknown_license)
      end
    end

    context 'when there is a license' do
      it 'returns nil' do
        expect(viewer.render_error).to be_nil
      end
    end
  end
end
