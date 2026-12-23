# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Checksummable do
  subject(:klass) do
    Class.new { include Checksummable }
  end

  describe ".crc32" do
    it 'returns the CRC32 of data' do
      expect(klass.crc32('abcd')).to eq 3984772369
    end
  end

  describe ".sha256_hexdigest" do
    it 'returns the SHA256 sum of the file' do
      expected = Digest::SHA256.file(__FILE__).hexdigest

      expect(klass.sha256_hexdigest(__FILE__)).to eq(expected)
    end
  end

  describe ".md5_hexdigest" do
    it 'returns the MD5 sum of the file' do
      expected = Digest::MD5.file(__FILE__).hexdigest

      expect(klass.md5_hexdigest(__FILE__)).to eq(expected)
    end
  end
end
