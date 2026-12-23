# frozen_string_literal: true

require 'spec_helper'
require_relative '../../tooling/lib/tooling/gettext_extractor'
require_relative '../support/matchers/abort_matcher'

RSpec.describe 'gettext', :silence_stdout, feature_category: :internationalization do
  let(:locale_path) { Rails.root.join('tmp/gettext_spec') }
  let(:pot_file_path) { File.join(locale_path, 'gitlab.pot') }

  before do
    Rake.application.rake_require('tasks/gettext')

    FileUtils.rm_r(locale_path) if Dir.exist?(locale_path)
    FileUtils.mkdir_p(locale_path)

    allow(Rails.root).to receive(:join).and_call_original
    allow(Rails.root).to receive(:join).with('locale').and_return(locale_path)
  end

  after do
    FileUtils.rm_r(locale_path) if Dir.exist?(locale_path)
  end

  describe ':compile' do
    let(:compile_command) do
      [
        "node", "./scripts/frontend/po_to_json.js",
        "--locale-root", Rails.root.join('locale').to_s,
        "--output-dir", Rails.root.join('app/assets/javascripts/locale').to_s
      ]
    end

    it 'creates a pot file and runs po-to-json conversion via node script' do
      expect(Kernel).to receive(:system).with(*compile_command).and_return(true)

      expect { run_rake_task('gettext:compile') }
        .to change { File.exist?(pot_file_path) }
        .to be_truthy
    end

    it 'aborts with non-successful po-to-json conversion via node script' do
      expect(Kernel).to receive(:system).with(*compile_command).and_return(false)

      expect { run_rake_task('gettext:compile') }.to abort_execution
    end
  end

  describe ':compile_cache' do
    let(:root) { Pathname.new(Dir.mktmpdir) }
    let(:po_fixture) { File.read(File.expand_path('../fixtures/valid.po', __dir__)) }
    let(:po_path) { root.join('locale/de/gitlab.po').to_s }
    let(:cache_path) { root.join('public/assets/translations/locale/de/gitlab.msgpack').to_s }

    def write_po(path, content = po_fixture)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end

    before do
      write_po(po_path)
      allow(Rails).to receive(:root).and_return(root)
    end

    after do
      FileUtils.rm_rf(root)
    end

    it 'writes a dump under public/assets/translations that loads to the parsed state',
      :aggregate_failures do
      expect { run_rake_task('gettext:compile_cache') }
        .to output(%r{^locale/de: verified identical$.*^Translation cache: 1 written and verified, 0 up to date$}m)
        .to_stdout

      expect(File.exist?(cache_path)).to be(true)
      expect(Gitlab::I18n::TranslationCache.fetch(po_path, root: root).first)
        .to eq(Gitlab::I18n::CachedPoRepository.parse_state(po_path))
    end

    it 'writes nothing under the locale folder' do
      run_rake_task('gettext:compile_cache')

      expect(Dir.glob(root.join('locale/**/*').to_s).select { |path| File.file?(path) }).to contain_exactly(po_path)
    end

    it 'writes a dump for locales in the jh/locale folder' do
      write_po(root.join('jh/locale/de/gitlab.po').to_s)

      run_rake_task('gettext:compile_cache')

      expect(File.exist?(root.join('public/assets/translations/jh/locale/de/gitlab.msgpack'))).to be(true)
    end

    it 'skips locales that cannot be selected at runtime' do
      write_po(root.join('locale/en_NZ/gitlab.po').to_s)

      run_rake_task('gettext:compile_cache')

      expect(File.exist?(cache_path)).to be(true)
      expect(File.exist?(root.join('public/assets/translations/locale/en_NZ/gitlab.msgpack'))).to be(false)
    end

    it 'skips up-to-date dumps' do
      run_rake_task('gettext:compile_cache')

      expect(Gitlab::I18n::CachedPoRepository).not_to receive(:parse_state)

      expect { run_rake_task('gettext:compile_cache') }
        .to output(/Translation cache: 0 written and verified, 1 up to date/).to_stdout
    end

    it 'aborts and removes a dump that does not load back to the parsed state', :aggregate_failures do
      allow(Gitlab::I18n::TranslationCache).to receive(:fetch).and_return([nil, 'corrupt'])

      expect { run_rake_task('gettext:compile_cache') }.to abort_execution
      expect(File.exist?(cache_path)).to be(false)
    end

    it 'aborts without a dump when the po file changes during the parse', :aggregate_failures do
      allow(Gitlab::I18n::CachedPoRepository).to receive(:parse_state).and_wrap_original do |original, path|
        original.call(path).tap { write_po(path, "#{po_fixture}\nmsgid \"New\"\nmsgstr \"Nuevo\"\n") }
      end

      expect { run_rake_task('gettext:compile_cache') }.to abort_execution
      expect(File.exist?(cache_path)).to be(false)
    end

    it 'regenerates stale dumps' do
      run_rake_task('gettext:compile_cache')
      write_po(po_path, "#{po_fixture}\nmsgid \"New\"\nmsgstr \"Nuevo\"\n")

      run_rake_task('gettext:compile_cache')

      expect(Gitlab::I18n::TranslationCache.fetch(po_path, root: root).first).to include('New' => 'Nuevo')
    end
  end

  describe ':regenerate' do
    let(:locale_nz_path) { File.join(locale_path, 'en_NZ') }
    let(:po_file_path) { File.join(locale_nz_path, 'gitlab.po') }
    let(:extractor) { instance_double(Tooling::GettextExtractor, generate_pot: '') }

    before do
      FileUtils.mkdir(locale_nz_path)
      File.write(po_file_path, fixture_file('valid.po'))

      # this task takes a *really* long time to complete, so stub it for the spec
      allow(Tooling::GettextExtractor).to receive(:new).and_return(extractor)
    end

    context 'when the locale folder is not found' do
      before do
        FileUtils.rm_r(locale_path) if Dir.exist?(locale_path)
      end

      it 'raises an error' do
        expect { run_rake_task('gettext:regenerate') }
          .to raise_error(/Cannot find '#{locale_path}' folder/)
      end
    end

    context 'when the gitlab.pot file cannot be generated' do
      it 'prints an error' do
        allow(File).to receive(:exist?).and_return(false)

        expect { run_rake_task('gettext:regenerate') }
          .to raise_error(/gitlab.pot file not generated/)
      end
    end
  end

  describe ':lint' do
    before do
      # Forking the large RSpec process gets CI jobs killed for memory
      allow(Parallel).to receive(:processor_count).and_return(0)

      # make sure we test on the fixture files, not the actual gitlab repo as
      # this takes a long time
      allow(Rails.root)
        .to receive(:join)
        .with('locale/*/gitlab.po')
        .and_return(File.join(locale_path, '*/gitlab.po'))
    end

    context 'when all PO files are valid' do
      before do
        nz_locale_path = File.join(locale_path, 'en_NZ')
        FileUtils.mkdir(nz_locale_path)

        po_file_path = File.join(nz_locale_path, 'gitlab.po')
        File.write(po_file_path, fixture_file('valid.po'))
        File.write(pot_file_path, fixture_file('valid.po'))
      end

      it 'completes without error' do
        expect { run_rake_task('gettext:lint') }
          .not_to raise_error
      end
    end

    context 'when there are invalid PO files' do
      before do
        nz_locale_path = File.join(locale_path, 'en_NZ')
        FileUtils.mkdir(nz_locale_path)

        po_file_path = File.join(nz_locale_path, 'gitlab.po')
        File.write(po_file_path, fixture_file('invalid.po'))
        File.write(pot_file_path, fixture_file('valid.po'))
      end

      it 'raises an error' do
        expect { run_rake_task('gettext:lint') }
          .to raise_error(/Not all PO-files are valid/)
      end
    end

    context 'when the .pot file is invalid' do
      before do
        nz_locale_path = File.join(locale_path, 'en_NZ')
        FileUtils.mkdir(nz_locale_path)

        po_file_path = File.join(nz_locale_path, 'gitlab.po')
        File.write(po_file_path, fixture_file('valid.po'))
        File.write(pot_file_path, fixture_file('invalid.po'))
      end

      it 'raises an error' do
        expect { run_rake_task('gettext:lint') }
          .to raise_error(/Not all PO-files are valid/)
      end
    end

    context 'when paths are given' do
      let(:valid_po_path) { File.join(locale_path, 'en_NZ', 'gitlab.po') }
      let(:invalid_po_path) { File.join(locale_path, 'fr', 'gitlab.po') }

      before do
        FileUtils.mkdir_p(File.dirname(valid_po_path))
        FileUtils.mkdir_p(File.dirname(invalid_po_path))
        File.write(valid_po_path, fixture_file('valid.po'))
        File.write(invalid_po_path, fixture_file('invalid.po'))
        File.write(pot_file_path, fixture_file('invalid.po'))
      end

      it 'lints only the given PO files' do
        expect { run_rake_task('gettext:lint', valid_po_path) }.not_to raise_error
      end

      it 'reports an invalid given PO file' do
        expect { run_rake_task('gettext:lint', valid_po_path, invalid_po_path) }
          .to raise_error(/Not all PO-files are valid: #{Regexp.escape(invalid_po_path)}\z/)
      end

      it 'lints the POT file without a locale' do
        expect(Gitlab::I18n::PoLinter).to receive(:new).with(po_path: pot_file_path).and_call_original

        expect { run_rake_task('gettext:lint', pot_file_path) }.to raise_error(/Not all PO-files are valid/)
      end
    end
  end
end
