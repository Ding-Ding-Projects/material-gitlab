# frozen_string_literal: true

require 'fileutils'
require 'openssl'
require 'pathname'
require 'fast_gettext'
require 'msgpack'

module Gitlab
  module I18n
    # Build-time msgpack dumps of parsed `gitlab.po` files, so Puma workers can skip
    # parsing the multi-megabyte `.po` file on the first request in a non-English locale.
    #
    # This file is loaded before the autoloader, so it must not depend on Rails or autoloaded constants.
    #
    # Dumps are build artifacts under `public/assets/translations`, the one build output that reaches every
    # CNG and Omnibus image. They are read only from the application root, never from user input.
    # A dump is a header followed by the state, as two consecutive msgpack objects, so a stale
    # dump is rejected before the state is deserialized.
    module TranslationCache
      FORMAT_VERSION = 1
      ENV_VARIABLE = 'GITLAB_TRANSLATIONS_CACHE_ENABLED'
      CACHE_DIR = 'public/assets/translations'

      class << self
        def enabled?
          %w[true 1].include?(ENV[ENV_VARIABLE])
        end

        def cache_path_for(po_path, root:)
          root = Pathname.new(root.to_s).expand_path
          relative_dir = Pathname.new(po_path.to_s).expand_path.dirname.relative_path_from(root)
          raise ArgumentError, "#{po_path} is not under #{root}" if relative_dir.each_filename.first == '..'

          root.join(CACHE_DIR, relative_dir, "#{File.basename(po_path.to_s, '.po')}.msgpack").to_s
        end

        def header_for(po_path)
          # String keys, because msgpack unpacks Symbol keys as Strings.
          {
            'format_version' => FORMAT_VERSION,
            # On Linux, Ruby's Digest::SHA256 doesn't use OpenSSL and is several times slower on a po file.
            'po_sha256' => OpenSSL::Digest::SHA256.file(po_path).hexdigest,
            'fast_gettext_version' => FastGettext::VERSION,
            'ignore_fuzzy' => true
          }
        end

        def dump(po_path, state, root:, header: header_for(po_path))
          cache_path = cache_path_for(po_path, root: root)
          FileUtils.mkdir_p(File.dirname(cache_path))
          temp_path = "#{cache_path}.#{Process.pid}.tmp"

          File.open(temp_path, 'wb') do |file|
            MessagePack::Packer.new(file).write(header).write(state).flush
          end

          File.rename(temp_path, cache_path)
        ensure
          FileUtils.rm_f(temp_path) if temp_path && File.exist?(temp_path)
        end

        def fresh?(po_path, root:)
          File.open(cache_path_for(po_path, root: root), 'rb') do |file|
            MessagePack::Unpacker.new(file).read == header_for(po_path)
          end
        rescue StandardError
          false
        end

        def fetch(po_path, root:)
          File.open(cache_path_for(po_path, root: root), 'rb') do |file|
            unpacker = MessagePack::Unpacker.new(file)
            next [nil, 'stale'] unless unpacker.read == header_for(po_path)

            state = unpacker.read
            state.is_a?(Hash) ? [state, 'hit'] : [nil, 'corrupt']
          end
        rescue Errno::ENOENT
          [nil, 'missing']
        rescue StandardError
          [nil, 'corrupt']
        end
      end
    end
  end
end
