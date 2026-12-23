# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # Keys that are rotated together, and the columns they encrypt. Each family has its own rotation, with
      # its own rotation ID, operations and {RotationState}, so that rotating one doesn't rescan the tables of
      # another. A table with columns of two families, such as `application_settings`, gets one operation per
      # family, each writing only its own columns.
      #
      # A family's name is the first job argument of its operations. Its keys come from
      # {Gitlab::Encryption::KeyProvider}, the current one last, and its rotation ID is salted with its own label, so
      # the same secret gives each family another ID. Each of its column types has `.for_model`.
      class KeyFamily
        # OWASP's PBKDF2-HMAC-SHA256 figure: the ID is logged, and an operator may set a weak key
        ROTATION_ID_ITERATIONS = 600_000

        attr_reader :name, :key_type, :rotation_id_label, :column_types

        def self.families
          @families ||= [
            new(
              name: 'db_key_base',
              key_type: :db_key_base,
              rotation_id_label: 'gitlab:db_key_base_rotation:v1',
              column_types: [AttrEncryptedColumn, TokenColumn],
              files: true,
              auto_start: true
            ),
            new(
              name: 'active_record_encryption',
              key_type: :active_record_encryption_primary_key,
              rotation_id_label: 'gitlab:active_record_encryption_rotation:v1',
              column_types: [ActiveRecordEncryptedColumn],
              files: false,
              auto_start: true
            )
          ].freeze
        end

        def self.names
          families.map(&:name)
        end

        # @raise [ArgumentError] when the family is unknown
        def self.find!(name)
          families.find { |family| family.name == name.to_s } ||
            raise(ArgumentError, "Unknown key family: #{name.inspect}")
        end

        def initialize(name:, key_type:, rotation_id_label:, column_types:, files:, auto_start:)
          @name = name
          @key_type = key_type
          @rotation_id_label = rotation_id_label
          @column_types = column_types
          @files = files
          @auto_start = auto_start
          # `[secrets, rotation_id]`
          @rotation_id_cache = Concurrent::AtomicReference.new
        end

        def files?
          @files
        end

        def auto_start?
          @auto_start
        end

        def keys
          Gitlab::Encryption::KeyProvider[key_type].decryption_keys
        end

        def rotating?
          keys.size > 1
        end

        # @note Derived from every configured key, in order, so removing a retired key starts a new rotation.
        #   `Key#id` has only 16 bits and names the current key alone. Cached per process for those keys,
        #   because PBKDF2 holds the GVL and the admin API and page compute it on every request.
        def current_rotation_id
          secrets = keys.map { |key| [key.secret.bytesize].pack('N') + key.secret.b }.join

          cached_secrets, cached_id = @rotation_id_cache.get
          return cached_id if cached_secrets == secrets

          OpenSSL::KDF.pbkdf2_hmac(secrets, salt: rotation_id_label, iterations: ROTATION_ID_ITERATIONS,
            length: 8, hash: 'sha256').unpack1('H*').tap do |id|
            @rotation_id_cache.set([secrets, id].freeze)
          end
        end

        def encrypted_columns(model)
          column_types.flat_map { |column_type| column_type.for_model(model) }
        end
      end
    end
  end
end
