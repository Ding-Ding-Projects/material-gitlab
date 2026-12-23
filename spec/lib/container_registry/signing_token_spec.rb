# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ContainerRegistry::SigningToken, feature_category: :container_registry do
  using RSpec::Parameterized::TableSyntax

  let(:rsa_key) { OpenSSL::PKey::RSA.generate(2048) }
  let(:key) { rsa_key }
  let(:key_file) do
    Tempfile.create('registry-signing-key').tap do |file|
      file.write(key.respond_to?(:to_pem) ? key.to_pem : key.private_to_pem)
      file.close
    end
  end

  subject(:token) { described_class.new(key_file.path) }

  after do
    described_class::KEYS.delete(key_file.path)
    FileUtils.rm_f(key_file.path)
  end

  it 'preserves the RSA algorithm and key ID', :aggregate_failures do
    expected = JSONWebToken::RSAToken.new(key_file.path)
    _, expected_headers = JWT.decode(expected.encoded, rsa_key.public_key, true, algorithm: 'RS256')

    token[:access] = [{ type: 'registry', name: 'statistics', actions: ['*'] }]
    claims, headers = JWT.decode(token.encoded, rsa_key.public_key, true, algorithm: 'RS256')

    expect(headers).to eq(expected_headers)
    expect(claims['access']).to eq([{ 'type' => 'registry', 'name' => 'statistics', 'actions' => ['*'] }])
  end

  describe '.decode' do
    it 'decodes a token using the configured key file without instantiating a token' do
      token[:access] = [{ type: 'registry', name: 'catalog', actions: ['*'] }]
      claims, headers = described_class.decode(token.encoded, key_file.path)

      expect(claims['access']).to eq([{ 'type' => 'registry', 'name' => 'catalog', 'actions' => ['*'] }])
      expect(headers['alg']).to eq('RS256')
    end
  end

  describe '#decode' do
    it 'decodes a token using the instance key file' do
      token[:access] = [{ type: 'registry', name: 'catalog', actions: ['*'] }]
      claims, headers = token.decode(token.encoded)

      expect(claims['access']).to eq([{ 'type' => 'registry', 'name' => 'catalog', 'actions' => ['*'] }])
      expect(headers['alg']).to eq('RS256')
    end
  end

  where(:curve, :algorithm) do
    'prime256v1' | 'ES256'
    'secp384r1' | 'ES384'
    'secp521r1' | 'ES512'
  end

  with_them do
    let(:key) { OpenSSL::PKey::EC.generate(curve) }

    it 'signs using the configured curve', :aggregate_failures do
      public_key = OpenSSL::PKey.read(key.public_to_der)
      _, headers = JWT.decode(token.encoded, public_key, true, algorithm: algorithm)

      expect(described_class.decode(token.encoded, key_file.path).last).to eq(headers)
      expect(headers).to include('alg' => algorithm, 'typ' => 'JWT')
      expect(headers['kid']).to match(/\A[A-Z2-7]{4}(?::[A-Z2-7]{4}){11}\z/)
    end
  end

  context 'when given an unsupported curve' do
    let(:key) { OpenSSL::PKey::EC.generate('secp256k1') }

    it 'rejects the key at load time without caching it', :aggregate_failures do
      expect { token.encoded }.to raise_error(described_class::InvalidKeyError, /must use prime256v1/)
      expect { described_class.decode('token', key_file.path) }
        .to raise_error(described_class::InvalidKeyError, /must use prime256v1/)
      expect(described_class::KEYS[key_file.path]).to be_nil
    end
  end

  context 'when given a non-RSA/EC key' do
    let(:key) { OpenSSL::PKey.generate_key('ED25519') }

    it 'rejects the key' do
      expect { token.encoded }.to raise_error(
        described_class::InvalidKeyError,
        /must be a private RSA or supported EC key/
      )
    end
  end

  context 'when given an RSA public key' do
    let(:key) { rsa_key.public_key }

    it 'rejects the key' do
      expect { token.encoded }.to raise_error(
        described_class::InvalidKeyError,
        /must be a private RSA or supported EC key/
      )
    end
  end

  context 'when given an EC public key' do
    let(:key) { OpenSSL::PKey.read(OpenSSL::PKey::EC.generate('prime256v1').public_to_der) }

    it 'rejects the key' do
      expect { token.encoded }.to raise_error(
        described_class::InvalidKeyError,
        /must be a private RSA or supported EC key/
      )
    end
  end

  context 'when given an encrypted PEM key' do
    let(:key_file) do
      Tempfile.create('registry-signing-key').tap do |file|
        file.write(rsa_key.to_pem(OpenSSL::Cipher.new('AES-256-CBC'), 'secret'))
        file.close
      end
    end

    it 'raises PKeyError immediately without prompting on stdin' do
      expect { token.encoded }.to raise_error(OpenSSL::PKey::PKeyError)
    end
  end

  context 'when decoding fails' do
    let(:ec_key) { OpenSSL::PKey::EC.generate('prime256v1') }

    it 'raises JWT::VerificationError when verified with the wrong key' do
      other_key = OpenSSL::PKey::RSA.generate(2048)
      wrong_token = JWT.encode({ iss: 'rspec' }, other_key, 'RS256')

      expect { described_class.decode(wrong_token, key_file.path) }.to raise_error(JWT::VerificationError)
    end

    it 'raises JWT::IncorrectAlgorithm when the token algorithm does not match the key' do
      ec_token = JWT.encode({ iss: 'rspec' }, ec_key, 'ES256')

      expect { described_class.decode(ec_token, key_file.path) }.to raise_error(JWT::IncorrectAlgorithm)
    end

    it 'raises JWT::ExpiredSignature when the token is expired' do
      expired_token = JWT.encode({ iss: 'rspec', exp: 1.minute.ago.to_i }, rsa_key, 'RS256')

      expect { described_class.decode(expired_token, key_file.path) }.to raise_error(JWT::ExpiredSignature)
    end
  end

  it 'caches the loaded key while mtime is unchanged' do
    expect(OpenSSL::PKey).to receive(:read).once.and_call_original

    token.encoded
    described_class.decode(token.encoded, key_file.path)
  end

  it 'reloads the key when the file changes', :aggregate_failures do
    token.encoded

    mtime = File.mtime(key_file.path)
    new_key = OpenSSL::PKey::EC.generate('secp384r1')
    File.write(key_file.path, new_key.to_pem)
    File.utime(mtime, mtime + 1, key_file.path)

    _, headers = JWT.decode(token.encoded, OpenSSL::PKey.read(new_key.public_to_der), true, algorithm: 'ES384')

    expect(headers['alg']).to eq('ES384')
  end
end
