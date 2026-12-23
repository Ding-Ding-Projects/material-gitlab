# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Todos::WidgetReloadWorker, :clean_gitlab_redis_shared_state, feature_category: :mobile do
  let_it_be(:user) { create(:user) }

  let(:response) do
    ServiceResponse.success(
      payload: { subscription_count: 0, results: { 'skipped_no_subscription' => 1 }, apns_results: {} }
    )
  end

  let(:service) { instance_double(::Notifications::MobilePush::SendWidgetReloadService, execute: response) }

  subject(:worker) { described_class.new }

  before do
    allow(::Notifications::MobilePush::SendWidgetReloadService).to receive(:new).with(user.id).and_return(service)
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [user.id] }

    # Inline Sidekiq would run the deferred follow-up at once and loop on the held lease.
    before do
      allow(described_class).to receive(:perform_in)
    end
  end

  it 'is not deferred on database health signals' do
    expect(described_class.defer_on_database_health_signal?).to be(false)
  end

  it 'deduplicates per user including scheduled jobs, until the job starts' do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executing)
    expect(described_class.get_deduplication_options).to include(including_scheduled: true)
  end

  describe '#perform' do
    it 'runs the reload service and logs its tallies' do
      expect(worker).to receive(:log_extra_metadata_on_done).with(:subscription_count, 0)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:results, { 'skipped_no_subscription' => 1 })
      expect(worker).to receive(:log_extra_metadata_on_done).with(:apns_results, {})

      worker.perform(user.id)

      expect(service).to have_received(:execute).once
    end

    it 'sends one reload per user per interval and schedules the next for its end' do
      allow(described_class).to receive(:perform_in)

      worker.perform(user.id)
      described_class.new.perform(user.id)

      expect(service).to have_received(:execute).once
      expect(described_class).to have_received(:perform_in)
        .with(a_value_between(1, described_class::MIN_INTERVAL.to_i + 1), user.id).once
    end

    it 'retries a second later when the lease has just expired' do
      lease = instance_double(Gitlab::ExclusiveLease, try_obtain: nil, ttl: nil)
      allow(Gitlab::ExclusiveLease).to receive(:new).and_return(lease)
      allow(described_class).to receive(:perform_in)

      worker.perform(user.id)

      expect(service).not_to have_received(:execute)
      expect(described_class).to have_received(:perform_in).with(1, user.id).once
    end

    it 'sends again once the interval has passed' do
      worker.perform(user.id)

      # The lease's expiry is Redis's clock, which time travel does not move.
      Gitlab::Redis::SharedState.with do |redis|
        redis.del(Gitlab::ExclusiveLease.redis_shared_state_key("todos:widget_reload_worker:#{user.id}"))
      end
      described_class.new.perform(user.id)

      expect(service).to have_received(:execute).twice
    end
  end
end
