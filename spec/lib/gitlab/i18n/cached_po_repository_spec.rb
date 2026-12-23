# frozen_string_literal: true

require 'fast_spec_helper'
require 'prometheus/client'

RSpec.describe Gitlab::I18n::CachedPoRepository, :aggregate_failures, feature_category: :internationalization do
  let(:tmp_dir) { Dir.mktmpdir }
  let(:locale_root) { File.join(tmp_dir, 'locale') }
  let(:po_path) { File.join(locale_root, 'de/gitlab.po') }
  let(:cache_enabled) { true }
  let(:options) { { path: locale_root, ignore_fuzzy: true, cache_enabled: cache_enabled, cache_root: tmp_dir } }
  let(:po_fixture) { File.read(File.expand_path('../../../fixtures/valid.po', __dir__)) }
  let(:cache) { Gitlab::I18n::TranslationCache }

  let(:cached_repository) { described_class.new('gitlab', options) }
  let(:stock_repository) { FastGettext::TranslationRepository.build('gitlab', options.merge(type: :po)) }

  let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
  let(:logger) { Gitlab::AppJsonLogger }

  before do
    FileUtils.mkdir_p(File.dirname(po_path))
    File.write(po_path, po_fixture)

    allow(Gitlab::Metrics).to receive(:counter)
      .with(:gitlab_i18n_translation_loads_total, anything).and_return(counter)
    allow(logger).to receive(:info)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  def dump_cache
    cache.dump(po_path, described_class.parse_state(po_path), root: tmp_dir)
  end

  def load_translations
    FastGettext.with_locale('de') { cached_repository.all_translations }
  end

  def expect_load_recorded(source:, cache_result:)
    expect(counter).to have_received(:increment).with(source: source, cache_result: cache_result, locale: 'de')
    expect(logger).to have_received(:info).with(
      a_hash_including(
        Labkit::Fields::LOG_MESSAGE => 'Translation locale loaded',
        Labkit::Fields::CLASS_NAME => described_class::CachedPoFile.name,
        Labkit::Fields::DURATION_S => a_kind_of(Float),
        source: source, cache_result: cache_result, locale: 'de', repository: 'locale'
      )
    )
  end

  it 'lists the locales found' do
    expect(cached_repository.available_locales).to eq(['de'])
  end

  it 'requires a cache root' do
    expect { described_class.new('gitlab', options.except(:cache_root)) }
      .to raise_error(ArgumentError, 'cache_root is required')
  end

  context 'with an up-to-date cache' do
    before do
      dump_cache
    end

    it 'does not parse the po file and records a cache hit' do
      expect(FastGettext::PoFile).not_to receive(:parse_po_file)

      load_translations

      expect_load_recorded(source: 'cache', cache_result: 'hit')
    end

    it 'returns the same translations, plurals and contexts as the stock repository' do
      stock = FastGettext.with_locale('de') { stock_repository.all_translations.to_h }
      cached = load_translations.to_h

      expect(stock).not_to be_empty
      expect(cached).to eq(stock)

      FastGettext.with_locale('de') do
        stock.each_key do |key|
          expect(cached_repository[key]).to eq(stock_repository[key])
        end

        expect(cached_repository.pluralisation_rule.call(1)).to eq(stock_repository.pluralisation_rule.call(1))
        expect(cached_repository.pluralisation_rule.call(2)).to eq(stock_repository.pluralisation_rule.call(2))
      end
    end

    context 'when the cache is disabled' do
      let(:cache_enabled) { false }

      it 'parses the po file and records it' do
        expect(FastGettext::PoFile).to receive(:parse_po_file).and_call_original

        load_translations

        expect_load_recorded(source: 'po', cache_result: 'disabled')
      end
    end

    context 'when ignore_fuzzy is disabled' do
      let(:options) { { path: locale_root, ignore_fuzzy: false, cache_enabled: true, cache_root: tmp_dir } }

      it 'parses the po file' do
        expect(FastGettext::PoFile).to receive(:parse_po_file).and_call_original

        load_translations

        expect_load_recorded(source: 'po', cache_result: 'disabled')
      end
    end

    context 'when the instrumentation raises' do
      before do
        allow(logger).to receive(:info).and_raise(StandardError)
      end

      it 'still returns the translations' do
        expect(load_translations).to eq(described_class.parse_state(po_path))
      end
    end

    context 'when Gitlab::Metrics is not loaded' do
      before do
        hide_const('Gitlab::Metrics')
      end

      it 'still logs the load' do
        load_translations

        expect(counter).not_to have_received(:increment)
        expect(logger).to have_received(:info).with(a_hash_including(source: 'cache', cache_result: 'hit'))
      end
    end

    context 'when Gitlab::AppJsonLogger is not loaded' do
      before do
        hide_const('Gitlab::AppJsonLogger')
      end

      it 'still counts the load' do
        load_translations

        expect(counter).to have_received(:increment).with(source: 'cache', cache_result: 'hit', locale: 'de')
        expect(logger).not_to have_received(:info)
      end
    end
  end

  context 'without a cache' do
    it 'parses the po file and records the reason' do
      expect(FastGettext::PoFile).to receive(:parse_po_file).and_call_original

      load_translations

      expect_load_recorded(source: 'po', cache_result: 'missing')
    end
  end

  context 'with a stale cache' do
    it 'parses the po file and records the reason' do
      dump_cache
      File.write(po_path, "#{po_fixture}\n")

      expect(FastGettext::PoFile).to receive(:parse_po_file).and_call_original

      load_translations

      expect_load_recorded(source: 'po', cache_result: 'stale')
    end
  end

  context 'with an in-memory MO file' do
    it 'parses it without looking up a dump' do
      mo_file = FastGettext::PoFile.parse_po_file(po_path, ignore_fuzzy: true)

      expect(cache).not_to receive(:fetch)

      po_file = described_class::CachedPoFile.new(mo_file, options)

      expect(po_file.data.to_h).to eq(described_class.parse_state(po_path))
    end
  end

  context 'with a jh/locale repository' do
    let(:locale_root) { File.join(tmp_dir, 'jh/locale') }

    it 'records the repository' do
      load_translations

      expect(logger).to have_received(:info).with(a_hash_including(repository: 'jh/locale'))
    end
  end

  %w[ja de fr].each do |locale|
    context "with the real #{locale} locale" do
      let(:po_path) { File.join(locale_root, locale, 'gitlab.po') }
      let(:po_fixture) { File.read(File.expand_path("../../../../locale/#{locale}/gitlab.po", __dir__)) }

      it 'loads the same translations from the dump as from the po file' do
        state = described_class.parse_state(po_path)
        cache.dump(po_path, state, root: tmp_dir)

        cached = FastGettext.with_locale(locale) { cached_repository.all_translations }

        expect(counter).to have_received(:increment).with(source: 'cache', cache_result: 'hit', locale: locale)
        expect(cached).to eq(state)
      end
    end
  end
end
