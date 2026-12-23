# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Template::GitignoreTemplate, feature_category: :source_code_management do
  subject(:template_class) { described_class }

  describe '.all' do
    it 'strips the gitignore suffix' do
      expect(template_class.all.first.name).not_to end_with('.gitignore')
    end

    it 'combines the globals and rest' do
      all = template_class.all.map(&:name)

      expect(all).to include('Vim')
      expect(all).to include('Ruby')
    end
  end

  describe '.find' do
    it 'returns nil if the file does not exist' do
      expect(template_class.find('mepmep-yadida')).to be_nil
    end

    it 'returns the Gitignore object of a valid file' do
      ruby = template_class.find('Ruby')

      expect(ruby).to be_a described_class
      expect(ruby.name).to eq('Ruby')
    end
  end

  describe '#content' do
    it 'loads the full file' do
      gitignore = template_class.new(Rails.root.join('vendor/gitignore/Ruby.gitignore'))

      expect(gitignore.name).to eq 'Ruby'
      expect(gitignore.content).to start_with('*.gem')
    end
  end
end
