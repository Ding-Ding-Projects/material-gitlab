# frozen_string_literal: true

require 'fast_spec_helper'

require 'rspec-parameterized'
require 'gitlab/rspec/stub_env'

RSpec.describe Gitlab::I18n::TranslationCache, feature_category: :internationalization do
  include StubENV

  let(:root) { Dir.mktmpdir }
  let(:po_path) { File.join(root, 'locale/de/gitlab.po') }
  let(:cache_path) { File.join(root, 'public/assets/translations/locale/de/gitlab.msgpack') }
  let(:state) { { 'Hello' => 'Bonjour', '' => "Plural-Forms: nplurals=2; plural=(n > 1);\n" } }

  before do
    FileUtils.mkdir_p(File.dirname(po_path))
    File.write(po_path, 'msgid "Hello"')
  end

  after do
    FileUtils.rm_rf(root)
  end

  describe '.cache_path_for' do
    it 'mirrors the po path under public/assets/translations' do
      expect(described_class.cache_path_for(po_path, root: root)).to eq(cache_path)
    end

    it 'keeps the jh/locale folder' do
      jh_po_path = File.join(root, 'jh/locale/de/gitlab.po')

      expect(described_class.cache_path_for(jh_po_path, root: Pathname.new(root)))
        .to eq(File.join(root, 'public/assets/translations/jh/locale/de/gitlab.msgpack'))
    end

    it 'rejects a po path outside the root' do
      expect { described_class.cache_path_for('/elsewhere/de/gitlab.po', root: root) }
        .to raise_error(ArgumentError, /is not under/)
    end
  end

  describe '.enabled?' do
    using RSpec::Parameterized::TableSyntax

    where(:value, :expected) do
      'true' | true
      '1'    | true
      'false' | false
      '0'    | false
      ''     | false
      nil    | false
    end

    with_them do
      it 'parses the environment variable' do
        stub_env(described_class::ENV_VARIABLE, value)

        expect(described_class.enabled?).to eq(expected)
      end
    end
  end

  describe '.dump' do
    it 'round-trips the state', :aggregate_failures do
      described_class.dump(po_path, state, root: root)

      expect(File.exist?(cache_path)).to be(true)
      expect(described_class.fetch(po_path, root: root).first).to eq(state)
    end

    it 'writes the given header' do
      header = described_class.header_for(po_path)
      File.write(po_path, 'msgid "Changed"')

      described_class.dump(po_path, state, root: root, header: header)

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'stale'])
    end

    it 'does not write next to the po file or leave temp files behind' do
      described_class.dump(po_path, state, root: root)

      expect(Dir.glob(File.join(root, '**/*'), File::FNM_DOTMATCH).select { |path| File.file?(path) })
        .to contain_exactly(po_path, cache_path)
    end

    it 'removes the temp file when the dump fails' do
      expect { described_class.dump(po_path, { 'Hello' => proc {} }, root: root) }.to raise_error(NoMethodError)

      expect(Dir.glob(File.join(root, '**/*'), File::FNM_DOTMATCH).select { |path| File.file?(path) })
        .to contain_exactly(po_path)
    end
  end

  describe '.fetch' do
    it 'returns the state on a hit' do
      described_class.dump(po_path, state, root: root)

      expect(described_class.fetch(po_path, root: root)).to eq([state, 'hit'])
    end

    it 'reports a missing dump' do
      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'missing'])
    end

    it 'reports a stale dump' do
      described_class.dump(po_path, state, root: root)
      File.write(po_path, 'msgid "Changed"')

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'stale'])
    end

    it 'reports a corrupt dump' do
      FileUtils.mkdir_p(File.dirname(cache_path))
      File.binwrite(cache_path, "\xC1") # never used in the msgpack format

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'corrupt'])
    end

    it 'reports a dump from another fast_gettext version as stale' do
      described_class.dump(po_path, state, root: root)
      stub_const('FastGettext::VERSION', '0.0.0')

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'stale'])
    end

    it 'reports a dump from another format version as stale' do
      described_class.dump(po_path, state, root: root)
      stub_const("#{described_class}::FORMAT_VERSION", described_class::FORMAT_VERSION + 1)

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'stale'])
    end

    it 'reports a truncated dump as corrupt' do
      described_class.dump(po_path, state, root: root)
      File.truncate(cache_path, File.size(cache_path) - 5)

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'corrupt'])
    end

    it 'reports a dump whose state is not a Hash as corrupt' do
      described_class.dump(po_path, 'not a hash', root: root)

      expect(described_class.fetch(po_path, root: root)).to eq([nil, 'corrupt'])
    end
  end

  describe '.fresh?' do
    it 'is false without a dump' do
      expect(described_class.fresh?(po_path, root: root)).to be(false)
    end

    it 'is true for an up-to-date dump' do
      described_class.dump(po_path, state, root: root)

      expect(described_class.fresh?(po_path, root: root)).to be(true)
    end

    it 'is false for a stale dump' do
      described_class.dump(po_path, state, root: root)
      File.write(po_path, 'msgid "Changed"')

      expect(described_class.fresh?(po_path, root: root)).to be(false)
    end
  end
end
