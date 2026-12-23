# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::RateLimit::RuleStore, :clean_gitlab_redis_rate_limiting, feature_category: :rate_limiting do
  subject(:store) { described_class.new }

  let(:other_process) { Labkit::RateLimit::RedisRuleStore.new(redis: Gitlab::Redis::RateLimiting) }

  def request_for(limiter, name, property: 'user')
    proto = Labkit::RateLimit::Config::Proto
    request = proto::PublishRulesRequest.new
    request.rate_limits[limiter] = proto::RuleList.new(rules: [
      proto::Rule.new(
        name: name, action: :ACTION_LIMIT, characteristics: [property], limit: 2, period_s: 60
      )
    ])
    request
  end

  it 'answers from the Redis store when the flag is on' do
    other_process.publish(request_for('applimiter_ai_action', 'ovr_a'))
    store.redis_store.refresh

    expect(store.override_rules('applimiter_ai_action').map(&:name)).to eq(['ovr_a'])
  end

  it 'answers from the memory store when the flag is off' do
    stub_feature_flags(rate_limit_rule_store: false)
    other_process.publish(request_for('applimiter_ai_action', 'ovr_a'))
    store.redis_store.refresh

    expect(store.override_rules('applimiter_ai_action')).to be_empty
  end

  it 'changes the generation when the flag changes', :aggregate_failures do
    stub_feature_flags(rate_limit_rule_store: false)
    off = store.generation
    stub_feature_flags(rate_limit_rule_store: true)

    expect(store.generation).not_to eq(off)
    expect(store.generation).to be_odd
    expect(off).to be_even
  end

  it 'publishes to the Redis store when the flag is on', :aggregate_failures do
    store.publish(request_for('applimiter_ai_action', 'ovr_a'))
    other_process.refresh

    expect(store.override_rules('applimiter_ai_action').map(&:name)).to eq(['ovr_a'])
    expect(other_process.override_rules('applimiter_ai_action').map(&:name)).to eq(['ovr_a'])
  end

  it 'publishes to the memory store when the flag is off', :aggregate_failures do
    stub_feature_flags(rate_limit_rule_store: false)
    store.publish(request_for('applimiter_ai_action', 'ovr_a'))
    other_process.refresh

    expect(store.override_rules('applimiter_ai_action').map(&:name)).to eq(['ovr_a'])
    expect(other_process.override_rules('applimiter_ai_action')).to be_empty
  end

  describe '#default_rules' do
    before do
      allow(store.redis_store).to receive(:default_rules).and_return([:redis_rule])
    end

    it 'answers from the Redis store when the flag is on' do
      expect(store.default_rules('applimiter_ai_action')).to eq([:redis_rule])
    end

    it 'does not answer from the Redis store when the flag is off' do
      stub_feature_flags(rate_limit_rule_store: false)

      expect(store.default_rules('applimiter_ai_action')).not_to eq([:redis_rule])
    end
  end

  describe 'starting the refresh' do
    before do
      allow(store.redis_store).to receive(:start)
    end

    it 'does not start it outside Puma and Sidekiq' do
      allow(Gitlab::Runtime).to receive_messages(puma?: false, sidekiq?: false)
      store.generation

      expect(store.redis_store).not_to have_received(:start)
    end

    it 'starts it once in Puma' do
      allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
      2.times { store.generation }

      expect(store.redis_store).to have_received(:start).once
    end

    it 'starts it once in Sidekiq' do
      allow(Gitlab::Runtime).to receive_messages(puma?: false, sidekiq?: true)
      2.times { store.generation }

      expect(store.redis_store).to have_received(:start).once
    end
  end

  def wait_for_stop
    store.instance_variable_get(:@stopper)&.join(5)
  end

  it 'stops the refresh when the flag goes off, and starts it again when it goes on', :aggregate_failures do
    allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
    allow(store.redis_store).to receive_messages(start: nil, stop: nil)
    store.generation
    stub_feature_flags(rate_limit_rule_store: false)
    2.times { store.generation }
    wait_for_stop

    expect(store.redis_store).to have_received(:stop).once

    stub_feature_flags(rate_limit_rule_store: true)
    store.generation

    expect(store.redis_store).to have_received(:start).twice
  end

  it 'does not stop a refresh that another request stopped while this one waited for the lock' do
    allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
    allow(store.redis_store).to receive_messages(start: nil, stop: nil)
    store.generation
    stub_feature_flags(rate_limit_rule_store: false)

    allow(store.instance_variable_get(:@refresh_lock)).to receive(:synchronize).and_wrap_original do |original, &block|
      store.instance_variable_set(:@refresh_started, false)
      original.call(&block)
    end
    store.generation
    wait_for_stop

    expect(store.redis_store).not_to have_received(:stop)
  end

  it 'stops the refresh on a later call when the stop thread could not be created', :aggregate_failures do
    allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
    allow(store.redis_store).to receive_messages(start: nil, stop: nil)
    store.generation
    stub_feature_flags(rate_limit_rule_store: false)

    allow(Thread).to receive(:new).and_raise(ThreadError)
    expect { store.generation }.to raise_error(ThreadError)

    allow(Thread).to receive(:new).and_call_original
    store.generation
    wait_for_stop

    expect(store.redis_store).to have_received(:stop).once
  end

  describe 'a refresh that is stopping' do
    let(:release_stop) { Queue.new }
    let(:flip_off) { Thread.new { store.generation } }

    before do
      allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
      allow(store.redis_store).to receive(:start)
      store.generation

      inside_stop = Queue.new
      stub_feature_flags(rate_limit_rule_store: false)
      allow(store.redis_store).to receive(:stop) do
        inside_stop << true
        release_stop.pop(timeout: 5)
      end

      flip_off
      inside_stop.pop(timeout: 5)
    end

    after do
      release_stop << true
      wait_for_stop
    end

    it 'does not make a request wait', :aggregate_failures do
      expect(flip_off.join(1)).to be_truthy
      expect(store.generation).to be_even
      expect(store.redis_store).to have_received(:stop).once
    end

    it 'is not started again until it has stopped', :aggregate_failures do
      stub_feature_flags(rate_limit_rule_store: true)
      request = Thread.new { store.generation }

      expect(request.join(5)).to be_truthy
      expect(request.value).to be_odd
      expect(store.redis_store).to have_received(:start).once

      release_stop << true
      wait_for_stop
      store.generation

      expect(store.redis_store).to have_received(:start).twice
    end
  end

  it 'does not stop a refresh that never started' do
    stub_feature_flags(rate_limit_rule_store: false)
    allow(store.redis_store).to receive(:stop)
    store.generation
    wait_for_stop

    expect(store.redis_store).not_to have_received(:stop)
  end

  it 'does not start the refresh while the flag is off' do
    stub_feature_flags(rate_limit_rule_store: false)
    allow(Gitlab::Runtime).to receive_messages(puma?: true, sidekiq?: false)
    expect(store.redis_store).not_to receive(:start)
    store.generation
  end

  context 'when reading the flag raises' do
    let(:limiter) do
      Labkit::RateLimit::Limiter.new(
        name: 'applimiter_ai_action',
        rules: [
          Labkit::RateLimit::Rule.new(
            name: 'limit_ai_action_by_user', characteristics: %i[user], limit: 5, period: 60, action: :limit
          )
        ],
        document: Labkit::RateLimit.config.rule_document,
        redis: Gitlab::Redis::RateLimiting,
        logger: Gitlab::AppLogger
      )
    end

    around do |example|
      original = Labkit::RateLimit.config.rule_store
      Labkit::RateLimit.config.rule_store = store
      example.run
    ensure
      Labkit::RateLimit.config.rule_store = original
    end

    it 'keeps the limiter rules and still returns a result', :aggregate_failures do
      other_process.publish(request_for('applimiter_ai_action', 'ovr_a'))
      store.redis_store.refresh
      expect(limiter.rules.map(&:name)).to include('ovr_a')

      allow(Feature).to receive(:enabled?).and_call_original
      allow(Feature).to receive(:enabled?).with(:rate_limit_rule_store, :instance).and_raise(StandardError, 'boom')

      expect(limiter.check({ user: 1 })).to be_a(Labkit::RateLimit::Result)
      expect(limiter.rules.map(&:name)).to include('ovr_a')
    end
  end
end
