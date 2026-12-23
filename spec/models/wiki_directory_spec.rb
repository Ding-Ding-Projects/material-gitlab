# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WikiDirectory do
  subject(:directory) { build(:wiki_directory) }

  describe 'validations' do
    it { is_expected.to validate_presence_of(:slug) }
  end

  describe '#initialize' do
    context 'when there are entries' do
      let(:entries) { [build(:wiki_page)] }
      let(:directory) { described_class.new('/path_up_to/dir', entries) }

      it 'sets the slug attribute' do
        expect(directory.slug).to eq('/path_up_to/dir')
      end

      it 'sets the entries attribute' do
        expect(directory.entries).to eq(entries)
      end
    end

    context 'when there are no entries' do
      let(:directory) { described_class.new('/path_up_to/dir') }

      it 'sets the slug attribute' do
        expect(directory.slug).to eq('/path_up_to/dir')
      end

      it 'sets the entries attribute to an empty array' do
        expect(directory.entries).to eq([])
      end
    end
  end

  describe '#title' do
    it 'returns the basename of the directory, with hyphens replaced by spaces' do
      directory.slug = 'parent'
      expect(directory.title).to eq('parent')

      directory.slug = 'parent/child'
      expect(directory.title).to eq('child')

      directory.slug = 'parent/child-foo'
      expect(directory.title).to eq('child foo')
    end
  end
end
