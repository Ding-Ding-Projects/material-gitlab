# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::RobotsTxt, feature_category: :tooling do
  before do
    described_class.instance_variable_set(:@parsed_robots_txt, nil)
  end

  after do
    described_class.instance_variable_set(:@parsed_robots_txt, nil)
  end

  describe '.robots_txt' do
    it 'reads public/robots.txt' do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with(Rails.root.join('public/robots.txt')).and_return("Disallow: /fixed\n")

      expect(described_class.robots_txt).to eq("Disallow: /fixed\n")
    end
  end

  describe '.disallowed?' do
    before do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read)
        .with(Rails.root.join('public/robots.txt'))
        .and_return("User-Agent: *\nDisallow: /fixed\n")
    end

    it 'disallows paths listed in robots.txt' do
      expect(described_class.disallowed?('/fixed')).to be(true)
    end

    it 'allows other paths' do
      expect(described_class.disallowed?('/')).to be(false)
    end
  end
end
