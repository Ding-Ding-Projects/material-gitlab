# frozen_string_literal: true

module ContainerRegistry
  class SigningToken < JSONWebToken::Token
    InvalidKeyError = Class.new(ArgumentError)

    EC_ALGORITHMS = {
      'prime256v1' => 'ES256',
      'secp384r1' => 'ES384',
      'secp521r1' => 'ES512'
    }.freeze

    CachedKey = Struct.new(:key, :algorithm, :kid, :mtime)
    KEYS = Concurrent::Map.new

    def self.decode(token, key_file)
      entry = load_key(key_file)
      JWT.decode(token, entry.key, true, algorithm: entry.algorithm)
    end

    def self.load_key(key_file)
      mtime = File.mtime(key_file)
      cached = KEYS[key_file]
      return cached if cached&.mtime == mtime

      signing_key = OpenSSL::PKey.read(File.read(key_file), '')
      supported_type = signing_key.is_a?(OpenSSL::PKey::RSA) || signing_key.is_a?(OpenSSL::PKey::EC)
      unless supported_type && signing_key.private?
        raise InvalidKeyError, 'Container Registry signing key must be a private RSA or supported EC key'
      end

      entry = CachedKey.new(signing_key, algorithm_for(signing_key), kid_for(signing_key), mtime)
      KEYS[key_file] = entry
      entry
    end

    def initialize(key_file)
      super()
      @key_file = key_file
    end

    def encoded
      entry = self.class.load_key(@key_file)
      JWT.encode(payload, entry.key, entry.algorithm, { kid: entry.kid, typ: 'JWT' })
    end

    def decode(token)
      self.class.decode(token, @key_file)
    end

    def self.algorithm_for(signing_key)
      return 'RS256' if signing_key.is_a?(OpenSSL::PKey::RSA)

      EC_ALGORITHMS.fetch(signing_key.group.curve_name) do
        raise InvalidKeyError, 'Container Registry signing key must use prime256v1, secp384r1, or secp521r1'
      end
    end
    private_class_method :algorithm_for

    def self.kid_for(signing_key)
      # The registry's libtrust key ID fingerprints the DER SubjectPublicKeyInfo.
      digest = Digest::SHA256.digest(signing_key.public_to_der)
      Base32.encode(digest[0, 30]).scan(/.{4}/).join(':')
    end
    private_class_method :kid_for
  end
end
